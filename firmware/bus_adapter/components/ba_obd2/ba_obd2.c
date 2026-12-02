// OBD-II mode 01 / mode 09 over ISO-TP (ISO 15765-2/-4). Formulas: SAE J1979.
#include "ba_obd2.h"

#include <string.h>

#define PAD 0x55          // ISO 15765 frame padding
#define SVC_CURRENT 0x01  // mode 01: current data
#define SVC_VEHICLE 0x09  // mode 09: vehicle information
#define PID_VIN 0x02
#define POSITIVE 0x40     // answer service = request service + 0x40
#define NEGATIVE 0x7F

#define PCI_SINGLE 0x0
#define PCI_FIRST 0x1
#define PCI_CONSECUTIVE 0x2
#define FC_CONTINUE 0x30  // flow control: clear to send, block size 0 (all), STmin 0

static void request(obd2_ctx_t *c, uint8_t service, uint8_t pid, int64_t now_ms) {
    const uint8_t f[8] = {0x02, service, pid, PAD, PAD, PAD, PAD, PAD};
    c->send(c->arg, c->cfg.request_id, f);
    c->requests++;
    c->waiting = true;
    c->waiting_since_ms = now_ms;
}

void obd2_init(obd2_ctx_t *c, const obd2_config_t *cfg, obd2_send_fn send, void *arg, int64_t now_ms) {
    memset(c, 0, sizeof *c);
    c->cfg = *cfg;
    if (c->cfg.pid_count > OBD2_MAX_PIDS) c->cfg.pid_count = OBD2_MAX_PIDS;
    c->send = send;
    c->arg = arg;
    c->next_at_ms = now_ms;
    c->vin_due_ms = now_ms;  // the VIN first: it identifies the vehicle
}

void obd2_tick(obd2_ctx_t *c, int64_t now_ms) {
    if (c->waiting && now_ms - c->waiting_since_ms >= (int64_t)c->cfg.timeout_ms) {
        c->waiting = false;
        c->rx_size = 0;
        c->timeouts++;
    }
    if (c->waiting || now_ms < c->next_at_ms || c->cfg.pid_count == 0) return;
    if (now_ms >= c->vin_due_ms) {
        request(c, SVC_VEHICLE, PID_VIN, now_ms);
        c->vin_due_ms = now_ms + c->cfg.vin_period_ms;
    } else {
        request(c, SVC_CURRENT, c->cfg.pids[c->next_pid], now_ms);
        c->next_pid = (c->next_pid + 1) % c->cfg.pid_count;
    }
    c->next_at_ms = now_ms + c->cfg.pid_spacing_ms;
}

static bool current_data(ba_vehicle_t *veh, const uint8_t *p, uint16_t n, int64_t now_ms) {
    if (n < 3) return false;
    uint8_t pid = p[1];
    const uint8_t *a = p + 2;  // A, B, C, D
    uint16_t len = (uint16_t)(n - 2);
    switch (pid) {
    case 0x0C:
        if (len < 2) return false;
        ba_vehicle_set(veh, BA_ENGINE_RPM, (float)(a[0] * 256 + a[1]) / 4.0f, now_ms);
        return true;
    case 0x0D:
        ba_vehicle_set(veh, BA_SPEED_KMH, (float)a[0], now_ms);
        return true;
    case 0x05:
        ba_vehicle_set(veh, BA_COOLANT_C, (float)a[0] - 40.0f, now_ms);
        return true;
    case 0x5E:
        if (len < 2) return false;
        ba_vehicle_set(veh, BA_FUEL_RATE_LPH, (float)(a[0] * 256 + a[1]) / 20.0f, now_ms);
        return true;
    case 0x2F:
        ba_vehicle_set(veh, BA_FUEL_LEVEL_PCT, (float)a[0] * 100.0f / 255.0f, now_ms);
        return true;
    case 0xA6:
        if (len < 4) return false;
        ba_vehicle_set(veh, BA_ODOMETER_KM,
                       (float)((uint32_t)a[0] << 24 | (uint32_t)a[1] << 16 | (uint32_t)a[2] << 8 | a[3]) / 10.0f,
                       now_ms);
        return true;
    case 0x01:  // monitor status: MIL bit 7, DTC count bits 6..0
        // MIL on is reported like the DM1 lamp byte (bits 7-6 = 01) so one field serves both buses
        ba_vehicle_set_dtcs(veh, a[0] & 0x7F, (a[0] & 0x80) ? 0x40 : 0x00, now_ms);
        return true;
    default:
        return false;
    }
}

static bool vehicle_info(obd2_ctx_t *c, const uint8_t *p, uint16_t n) {
    if (n < 2 || p[1] != PID_VIN) return false;
    // 49 02 [count] VIN(17): the count byte is absent on some older ECUs
    const uint8_t *v = p + 2;
    uint16_t len = (uint16_t)(n - 2);
    if (len > 17) {
        v += len - 17;
        len = 17;
    }
    char vin[18];
    int k = 0;
    for (uint16_t i = 0; i < len; i++)
        if (v[i] > 0x20 && v[i] < 0x7F) vin[k++] = (char)v[i];
    vin[k] = 0;
    if (k == 0) return false;
    memcpy(c->vin, vin, (size_t)k + 1);
    return true;
}

static bool answer(obd2_ctx_t *c, ba_vehicle_t *veh, const uint8_t *p, uint16_t n, int64_t now_ms) {
    c->waiting = false;
    if (n < 1) return false;
    if (p[0] == NEGATIVE) return false;  // 7F service code: refused
    c->answers++;
    if (p[0] == (SVC_CURRENT | POSITIVE)) return current_data(veh, p, n, now_ms);
    if (p[0] == (SVC_VEHICLE | POSITIVE)) return vehicle_info(c, p, n);
    return false;
}

bool obd2_on_frame(obd2_ctx_t *c, ba_vehicle_t *veh, uint32_t id, bool extended, const uint8_t *d, uint8_t len,
                   int64_t now_ms) {
    if (extended || id != c->cfg.response_id || len < 2) return false;
    switch (d[0] >> 4) {
    case PCI_SINGLE: {
        uint8_t n = d[0] & 0x0F;
        if (n == 0 || n > len - 1) return false;
        return answer(c, veh, d + 1, n, now_ms);
    }
    case PCI_FIRST: {
        uint16_t size = (uint16_t)((d[0] & 0x0F) << 8 | d[1]);
        if (size > OBD2_ISOTP_MAX || len < 8) {
            c->rx_size = 0;
            return false;
        }
        c->rx_size = size;
        memcpy(c->rx, d + 2, 6);
        c->rx_len = 6;
        c->rx_next_sn = 1;
        const uint8_t fc[8] = {FC_CONTINUE, 0x00, 0x00, PAD, PAD, PAD, PAD, PAD};
        c->send(c->arg, c->cfg.ecu_request_id, fc);
        c->waiting_since_ms = now_ms;  // the session is alive
        return false;
    }
    case PCI_CONSECUTIVE: {
        if (c->rx_size == 0 || (d[0] & 0x0F) != c->rx_next_sn) {
            c->rx_size = 0;  // lost or out of order: the request times out
            return false;
        }
        c->rx_next_sn = (uint8_t)((c->rx_next_sn + 1) & 0x0F);
        for (int i = 1; i < len && c->rx_len < c->rx_size; i++) c->rx[c->rx_len++] = d[i];
        c->waiting_since_ms = now_ms;
        if (c->rx_len < c->rx_size) return false;
        uint16_t size = c->rx_size;
        c->rx_size = 0;
        return answer(c, veh, c->rx, size, now_ms);
    }
    default:
        return false;
    }
}
