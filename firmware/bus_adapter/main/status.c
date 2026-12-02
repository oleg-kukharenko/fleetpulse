#include "status.h"

#include <string.h>

#include "ba_vehicle.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"

static SemaphoreHandle_t s_lock;
static ba_vehicle_t s_vehicle;
static ba_status_t s_st;

int64_t status_now_ms(void) { return esp_timer_get_time() / 1000; }

void status_init(void) { s_lock = xSemaphoreCreateMutex(); }

void status_selftest(bool pass, int failed) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    s_st.selftest_pass = pass;
    s_st.selftest_failed = failed;
    xSemaphoreGive(s_lock);
}

void status_frame(const ba_frame_t *f) {
    int64_t now = status_now_ms();
    xSemaphoreTake(s_lock, portMAX_DELAY);
    ba_vehicle_feed(&s_vehicle, f->id, f->extended, f->data, f->dlc, now);
    s_st.frames_total++;
    memmove(&s_st.frames[1], &s_st.frames[0], sizeof s_st.frames[0] * (BA_FRAMES_KEPT - 1));
    s_st.frames[0] = (ba_frame_rec_t){.f = *f, .at_ms = now};
    if (s_st.frames_n < BA_FRAMES_KEPT) s_st.frames_n++;
    xSemaphoreGive(s_lock);
}

void status_period(uint32_t frames_per_s, uint8_t rec, const ba_bus_diag_t *diag) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    s_st.running = diag->running;
    if (diag->message_error) s_st.message_errors++;
    if (diag->rx_overflow) s_st.rx_overflows++;
    s_st.frames_per_s = frames_per_s;
    s_st.rec = rec;
    xSemaphoreGive(s_lock);
}

void status_vehicle(fleetpulse_v1_VehicleData *out) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    ba_vehicle_fill(&s_vehicle, status_now_ms(), BA_CFG_PROTOCOL_BLE_ADAPTER_STALE_AFTER_MS,
                    BA_CFG_BUS_ADAPTER_REQUESTS_COUNTER_VALID_MS, out);
    out->frames_per_s = s_st.frames_per_s;
    out->rx_errors = s_st.rec;
    out->listen_only = s_st.listen_only;
    strncpy(out->vin, s_st.vin, sizeof out->vin - 1);
    xSemaphoreGive(s_lock);
}

void status_copy(ba_status_t *out) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    *out = s_st;
    xSemaphoreGive(s_lock);
}

void status_listen_only(bool on) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    s_st.listen_only = on;
    xSemaphoreGive(s_lock);
}

void status_request(int slot, uint32_t pgn, const char *result, const char *text) {
    if (slot < 0 || slot >= BA_REQ_KEPT) return;
    xSemaphoreTake(s_lock, portMAX_DELAY);
    ba_req_rec_t *r = &s_st.requests[slot];
    r->pgn = pgn;
    r->result = result;
    r->at_ms = status_now_ms();
    if (text != NULL) {
        strncpy(r->text, text, sizeof r->text - 1);
        r->text[sizeof r->text - 1] = 0;
    }
    xSemaphoreGive(s_lock);
}

void status_vin(const char *vin) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    strncpy(s_st.vin, vin, sizeof s_st.vin - 1);
    s_st.vin[sizeof s_st.vin - 1] = 0;
    xSemaphoreGive(s_lock);
}

void status_decode(uint32_t id, const uint8_t *data, uint8_t len) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    ba_vehicle_feed(&s_vehicle, id, true, data, len, status_now_ms());
    xSemaphoreGive(s_lock);
}

int status_dtcs(ba_dtc_t *out, int cap) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    int n = s_vehicle.dtc_count < cap ? s_vehicle.dtc_count : cap;
    if (n > BA_DTC_KEPT) n = BA_DTC_KEPT;
    memcpy(out, s_vehicle.dtc, sizeof out[0] * (size_t)n);
    xSemaphoreGive(s_lock);
    return n;
}

void status_bus(fleetpulse_v1_VehicleBus bus) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    s_vehicle.bus = bus;
    xSemaphoreGive(s_lock);
}

bool status_obd2(obd2_ctx_t *c, const ba_frame_t *f) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    char before = c->vin[0];
    obd2_on_frame(c, &s_vehicle, f->id, f->extended, f->data, f->dlc, status_now_ms());
    bool vin = c->vin[0] != 0 && before == 0;
    xSemaphoreGive(s_lock);
    return vin;
}
