// FleetPulse bus adapter (spec §6.14): ESP32-S3 + SN65HVD230 transceiver module on
// the built-in CAN controller (TWAI).
// 1. Bus: OBD-II (J1962, the default) — mode 01 PIDs and the VIN on request —
//    or J1939 — broadcast groups, DM1, requests of engine hours, VIN, IDs, DM2.
//    The protocol is chosen in the app (AdapterControl over BLE) or on the page.
// 2. BLE peripheral: the module (S3 block) reads / subscribes to VehicleData.
// 3. Wi-Fi (home network, or its own setup access point) and a web page:
//    bus values, statistics, requests, the last frames, network and protocol.
// Pins and bus settings: config/bus_adapter.yaml; BLE contract:
// config/protocol.yaml ble.adapter (ba_config_gen.h).
#include <inttypes.h>
#include <stdio.h>
#include <string.h>

#include "ba_config_gen.h"
#include "ba_obd2.h"
#include "ble.h"
#include "bus_protocol.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "nvs_flash.h"
#include "requests.h"
#include "status.h"
#include "twai_bus.h"
#include "web.h"
#include "wifi.h"

#define CFG(x) BA_CFG_BUS_ADAPTER_##x

static const char *TAG = "bus";

static void print_frame(const ba_frame_t *f) {
    if (f->extended) {
        // J1939: priority 28..26, PGN 25..8, source address 7..0
        uint32_t pgn = (f->id >> 8) & 0x3FFFF;
        if (((pgn >> 8) & 0xFF) < 240) pgn &= 0x3FF00;  // PDU1: PS is the destination
        printf("  %08" PRIX32 "  pgn %6" PRIu32 " sa %02" PRIX32 "  [%u]", f->id, pgn, f->id & 0xFF, f->dlc);
    } else {
        printf("  %03" PRIX32 "                      [%u]", f->id, f->dlc);
    }
    for (int i = 0; i < f->dlc; i++) printf(" %02X", f->data[i]);
    printf("\n");
}

// One line of the decoded values; absent values as "-".
static void print_vehicle(void) {
    fleetpulse_v1_VehicleData v;
    status_vehicle(&v);
    if (!(v.has_engine_rpm || v.has_speed_kmh || v.has_coolant_c || v.has_fuel_rate_lph || v.has_engine_hours ||
          v.has_fuel_used_l || v.has_odometer_km || v.active_dtcs))
        return;
    char line[200];
    int n = snprintf(line, sizeof line, "[veh]");
#define VAL(has, val, fmt, name)                                                                     \
    n += snprintf(line + n, sizeof line - (size_t)n, has ? "  " name " " fmt : "  " name " -", val); \
    if (n >= (int)sizeof line) n = sizeof line - 1;
    VAL(v.has_engine_rpm, v.engine_rpm, "%.0f", "rpm")
    VAL(v.has_speed_kmh, v.speed_kmh, "%.1f km/h", "speed")
    VAL(v.has_coolant_c, v.coolant_c, "%.0f C", "coolant")
    VAL(v.has_fuel_rate_lph, v.fuel_rate_lph, "%.1f L/h", "fuel")
    VAL(v.has_engine_hours, v.engine_hours, "%.1f h", "hours")
    VAL(v.has_fuel_used_l, v.fuel_used_l, "%.0f L", "used")
    VAL(v.has_odometer_km, v.odometer_km, "%.1f km", "odo")
#undef VAL
    if (v.active_dtcs) n += snprintf(line + n, sizeof line - (size_t)n, "  DM1 %u codes, lamps %02X",
                                     (unsigned)v.active_dtcs, (unsigned)v.dm1_lamps);
    if (n >= (int)sizeof line) n = sizeof line - 1;
    printf("%s\n", line);
}

// The bus loop: frames to the decoders, requests, statistics.
static void bus_loop(void) {
    esp_err_t err = twai_bus_start();
    status_selftest(err == ESP_OK, err == ESP_OK ? 0 : 1);
    status_listen_only(twai_bus_listen_only());
    printf("\n=== TWAI %s monitor, %d kbit/s, TX GPIO%d RX GPIO%d (%s) ===\n",
           twai_bus_listen_only() ? "listen-only" : "normal-mode", (int)(bus_protocol_bitrate() / 1000), CFG(GPIO_TWAI_TX),
           CFG(GPIO_TWAI_RX),
           err != ESP_OK              ? esp_err_to_name(err)
           : twai_bus_listen_only()   ? "never acknowledges or sends"
                                      : "ACKs frames; sends J1939 requests only");
    if (err != ESP_OK) return;
    bool obd = bus_protocol() == fleetpulse_v1_VehicleBus_OBD2;
    static const uint8_t PIDS[] = CFG(OBD2_PIDS);
    static obd2_ctx_t obd2;
    if (obd) {
        obd2_config_t oc = {
            .request_id = CFG(OBD2_REQUEST_ID),
            .ecu_request_id = CFG(OBD2_ECU_REQUEST_ID),
            .response_id = CFG(OBD2_RESPONSE_ID),
            .pid_count = (int)sizeof PIDS,
            .pid_spacing_ms = (uint32_t)(1000.0f / (CFG(OBD2_POLL_HZ) * (float)sizeof PIDS)),
            .vin_period_ms = CFG(OBD2_VIN_PERIOD_MS),
            .timeout_ms = CFG(OBD2_RESPONSE_TIMEOUT_MS),
        };
        memcpy(oc.pids, PIDS, sizeof PIDS);
        obd2_init(&obd2, &oc, twai_bus_send_std, NULL, status_now_ms());
    } else {
        requests_init(twai_bus_send, NULL, status_now_ms());
    }
    TickType_t last_tick = xTaskGetTickCount();
    uint32_t total = 0, in_period = 0, shown = 0;
    twai_bus_status_t prev = {0};
    TickType_t period_start = xTaskGetTickCount();
    for (;;) {
        ba_frame_t f;
        if (twai_bus_receive(&f, CFG(TWAI_RECEIVE_WAIT_MS))) {
            status_frame(&f);
            if (obd) {
                if (status_obd2(&obd2, &f)) status_vin(obd2.vin);
            } else if (f.extended) {
                requests_on_frame(f.id, f.data, f.dlc, status_now_ms());
            }
            total++;
            in_period++;
            if (shown < CFG(MONITOR_FRAMES_SHOWN_PER_PERIOD)) {
                print_frame(&f);
                shown++;
            }
        }
        TickType_t now = xTaskGetTickCount();
        if (now - last_tick >= pdMS_TO_TICKS(CFG(REQUESTS_TICK_MS))) {
            if (obd) obd2_tick(&obd2, status_now_ms());
            else requests_tick(status_now_ms());
            last_tick = now;
        }
        if (now - period_start < pdMS_TO_TICKS(CFG(MONITOR_STATS_PERIOD_MS))) continue;
        twai_bus_status_t st;
        twai_bus_status(&st);
        ba_bus_diag_t diag = {
            .running = st.running,
            .message_error = st.bus_errors != prev.bus_errors,
            .rx_overflow = st.rx_missed != prev.rx_missed,
        };
        float secs = (float)(now - period_start) * portTICK_PERIOD_MS / 1000.0f;
        status_period((uint32_t)(in_period / secs + 0.5f), (uint8_t)(st.rec > 255 ? 255 : st.rec), &diag);
        printf("[twai] %.0f frames/s  total %" PRIu32 "  %s  REC %" PRIu32 "  bus errors +%" PRIu32 "  lost +%" PRIu32
               "  module %s\n",
               in_period / secs, total, st.running ? "running" : "NOT RUNNING", st.rec, st.bus_errors - prev.bus_errors,
               st.rx_missed - prev.rx_missed, ba_ble_linked() ? "linked" : "not linked");
        print_vehicle();
        prev = st;
        in_period = shown = 0;
        period_start = now;
    }
}

void app_main(void) {
    status_init();
    // NVS: radio calibration, Wi-Fi network, the bus protocol.
    esp_err_t nvs = nvs_flash_init();
    if (nvs == ESP_ERR_NVS_NO_FREE_PAGES || nvs == ESP_ERR_NVS_NEW_VERSION_FOUND) {
        nvs_flash_erase();
        nvs_flash_init();
    }
    bus_protocol_load();
    status_bus(bus_protocol());
    vTaskDelay(pdMS_TO_TICKS(1500));  // let the USB console attach
    printf("[bus] protocol %s, %" PRIu32 " bit/s\n", bus_protocol_name(bus_protocol()), bus_protocol_bitrate());
    esp_err_t err = ba_ble_start(status_vehicle);
    if (err != ESP_OK) ESP_LOGE(TAG, "BLE: %s", esp_err_to_name(err));
    err = ba_wifi_start();
    if (err != ESP_OK) ESP_LOGE(TAG, "Wi-Fi: %s", esp_err_to_name(err));
    err = ba_web_start();
    if (err != ESP_OK) ESP_LOGE(TAG, "web: %s", esp_err_to_name(err));
    bus_loop();
}
