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

void status_frame(const mcp2515_frame_t *f) {
    int64_t now = status_now_ms();
    xSemaphoreTake(s_lock, portMAX_DELAY);
    ba_vehicle_feed(&s_vehicle, f->id, f->extended, f->data, f->dlc, now);
    s_st.frames_total++;
    memmove(&s_st.frames[1], &s_st.frames[0], sizeof s_st.frames[0] * (BA_FRAMES_KEPT - 1));
    s_st.frames[0] = (ba_frame_rec_t){.f = *f, .at_ms = now};
    if (s_st.frames_n < BA_FRAMES_KEPT) s_st.frames_n++;
    xSemaphoreGive(s_lock);
}

void status_period(uint32_t frames_per_s, uint8_t eflg, uint8_t rec, const mcp2515_diag_t *diag) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    s_st.opmode = diag->opmode;
    if (diag->message_error) s_st.message_errors++;
    if (diag->rx_overflow) s_st.rx_overflows++;
    s_st.frames_per_s = frames_per_s;
    s_st.eflg = eflg;
    s_st.rec = rec;
    xSemaphoreGive(s_lock);
}

void status_vehicle(fleetpulse_v1_VehicleData *out) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    ba_vehicle_fill(&s_vehicle, status_now_ms(), BA_CFG_PROTOCOL_BLE_ADAPTER_STALE_AFTER_MS, out);
    out->frames_per_s = s_st.frames_per_s;
    out->rx_errors = s_st.rec;
    out->listen_only = true;
    xSemaphoreGive(s_lock);
}

void status_copy(ba_status_t *out) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    *out = s_st;
    xSemaphoreGive(s_lock);
}
