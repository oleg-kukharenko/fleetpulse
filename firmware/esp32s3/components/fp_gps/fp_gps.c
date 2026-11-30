#include "fp_gps.h"

#include <inttypes.h>
#include <string.h>

#include "driver/uart.h"
#include "esp_check.h"
#include "esp_log.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "freertos/task.h"

#include "fp_config_gen.h"
#include "nmea.h"

static const char *TAG = "fp_gps";

#define PORT ((uart_port_t)FP_CFG_DEVICE_GPS_UART_PORT)
static const uint32_t BAUDS[] = FP_CFG_DEVICE_GPS_BAUD_CANDIDATES;
#define BAUD_COUNT FP_CFG_DEVICE_GPS_BAUD_CANDIDATES_COUNT
#define READ_CHUNK 128
#define READ_TIMEOUT_MS 50

static SemaphoreHandle_t s_lock;
static fp_gps_state_t s_state;
static bool s_have_state;

typedef struct {
    char line[FP_CFG_DEVICE_GPS_LINE_MAX_BYTES + 1];
    size_t len;
    bool overflow;
    uint32_t ok, bad_checksum, malformed, too_long;
    bool rmc_valid;
    uint8_t gga_quality;
} reader_t;

static void apply(const nmea_sentence_t *s, reader_t *r)
{
    xSemaphoreTake(s_lock, portMAX_DELAY);
    fp_gps_state_t *st = &s_state;
    if (s->type == NMEA_RMC) {
        const nmea_rmc_t *m = &s->rmc;
        r->rmc_valid = m->valid;
        if (m->valid && m->has_position) {
            st->lat_deg = m->lat_deg;
            st->lon_deg = m->lon_deg;
        }
        if (m->has_speed) st->speed_mps = m->speed_mps;
        if (m->has_course) st->heading_deg = m->course_deg;
        st->has_utc = nmea_utc_to_epoch_ms(&m->utc, &st->utc_ms) && m->valid;
    } else {
        const nmea_gga_t *g = &s->gga;
        r->gga_quality = g->quality;
        st->satellites = g->satellites;
        if (g->has_hdop) st->hdop = g->hdop;
        if (g->has_altitude) st->altitude_m = g->altitude_m;
    }
    st->fix = r->rmc_valid && r->gga_quality > 0;
    st->updated_us = esp_timer_get_time();
    s_have_state = true;
    xSemaphoreGive(s_lock);
}

/* One complete line: returns true when it was a valid NMEA sentence. */
static bool on_line(reader_t *r, uint32_t *to_log)
{
    nmea_sentence_t s;
    nmea_result_t res = nmea_parse(r->line, &s);
    if (*to_log > 0 && res != NMEA_MALFORMED) {
        ESP_LOGI(TAG, "%s", r->line);
        (*to_log)--;
    }
    switch (res) {
    case NMEA_OK:
        r->ok++;
        apply(&s, r);
        return true;
    case NMEA_UNSUPPORTED:
        r->ok++;
        return true; /* a valid sentence (GSV, VTG, ...): the baud rate is right */
    case NMEA_BAD_CHECKSUM:
        r->bad_checksum++;
        return false;
    default:
        r->malformed++;
        return false;
    }
}

/* Feed bytes; returns the number of valid sentences completed. */
static int feed(reader_t *r, const uint8_t *data, int n, uint32_t *to_log)
{
    int valid = 0;
    for (int i = 0; i < n; i++) {
        char c = (char)data[i];
        if (c == '$') { /* a new sentence always restarts the line */
            r->len = 0;
            r->overflow = false;
        }
        if (c == '\r' || c == '\n') {
            if (r->len > 0 && !r->overflow) {
                r->line[r->len] = '\0';
                valid += on_line(r, to_log);
            } else if (r->overflow) {
                r->too_long++;
            }
            r->len = 0;
            r->overflow = false;
        } else if (r->len < sizeof r->line - 1) {
            r->line[r->len++] = c;
        } else {
            r->overflow = true;
        }
    }
    return valid;
}

static void log_status(const reader_t *r, uint32_t baud)
{
    fp_gps_state_t st;
    bool have = fp_gps_get(&st);
    if (have && st.fix) {
        ESP_LOGI(TAG, "%" PRIu32 " Bd: FIX %.6f, %.6f, %u sat, HDOP %.1f, %.1f m/s, alt %.0f m; ok %" PRIu32
                 ", bad %" PRIu32 "/%" PRIu32 "/%" PRIu32,
                 baud, st.lat_deg, st.lon_deg, st.satellites, st.hdop, st.speed_mps, st.altitude_m, r->ok,
                 r->bad_checksum, r->malformed, r->too_long);
    } else {
        ESP_LOGI(TAG, "%" PRIu32 " Bd: no fix, %u sat; ok %" PRIu32 ", bad %" PRIu32 "/%" PRIu32 "/%" PRIu32, baud,
                 have ? st.satellites : 0, r->ok, r->bad_checksum, r->malformed, r->too_long);
    }
}

static void gps_task(void *arg)
{
    (void)arg;
    static reader_t r;
    uint8_t buf[READ_CHUNK];
    size_t baud_i = 0;
    bool locked = false;
    uint32_t to_log = 0;
    int64_t window_start_us = esp_timer_get_time();
    int64_t last_valid_us = window_start_us;
    int64_t last_status_us = window_start_us;

    uart_set_baudrate(PORT, BAUDS[baud_i]);
    for (;;) {
        int n = uart_read_bytes(PORT, buf, sizeof buf, pdMS_TO_TICKS(READ_TIMEOUT_MS));
        int64_t now = esp_timer_get_time();
        if (n > 0 && feed(&r, buf, n, &to_log) > 0) {
            last_valid_us = now;
            if (!locked) {
                locked = true;
                to_log = FP_CFG_DEVICE_GPS_LOG_FIRST_LINES;
                ESP_LOGI(TAG, "NMEA at %" PRIu32 " Bd", BAUDS[baud_i]);
            }
        }
        if (locked && now - last_valid_us > (int64_t)FP_CFG_DEVICE_GPS_SILENCE_TIMEOUT_MS * 1000) {
            ESP_LOGW(TAG, "no valid NMEA for %d ms at %" PRIu32 " Bd: autobaud again",
                     FP_CFG_DEVICE_GPS_SILENCE_TIMEOUT_MS, BAUDS[baud_i]);
            locked = false;
            window_start_us = now;
        }
        if (!locked && now - window_start_us > (int64_t)FP_CFG_DEVICE_GPS_AUTOBAUD_PROBE_MS * 1000) {
            baud_i = (baud_i + 1) % BAUD_COUNT;
            uart_set_baudrate(PORT, BAUDS[baud_i]);
            uart_flush_input(PORT);
            r.len = 0;
            window_start_us = now;
        }
        if (now - last_status_us >= (int64_t)FP_CFG_DEVICE_GPS_STATUS_LOG_PERIOD_MS * 1000) {
            if (locked) {
                log_status(&r, BAUDS[baud_i]);
            } else {
                ESP_LOGW(TAG, "searching: no valid NMEA (RX GPIO %d), probing %" PRIu32 " Bd",
                         FP_CFG_DEVICE_GPIO_GPS_UART_RX, BAUDS[baud_i]);
            }
            last_status_us = now;
        }
    }
}

bool fp_gps_get(fp_gps_state_t *out)
{
    if (!s_lock) {
        return false;
    }
    xSemaphoreTake(s_lock, portMAX_DELAY);
    *out = s_state;
    bool have = s_have_state;
    xSemaphoreGive(s_lock);
    return have;
}

esp_err_t fp_gps_start(void)
{
    s_lock = xSemaphoreCreateMutex();
    ESP_RETURN_ON_FALSE(s_lock, ESP_ERR_NO_MEM, TAG, "lock");
    uart_config_t cfg = {
        .baud_rate = (int)BAUDS[0],
        .data_bits = UART_DATA_8_BITS,
        .parity = UART_PARITY_DISABLE,
        .stop_bits = UART_STOP_BITS_1,
        .flow_ctrl = UART_HW_FLOWCTRL_DISABLE,
        .source_clk = UART_SCLK_DEFAULT,
    };
    ESP_RETURN_ON_ERROR(uart_driver_install(PORT, FP_CFG_DEVICE_GPS_RX_BUFFER_BYTES, 0, 0, NULL, 0), TAG, "driver");
    ESP_RETURN_ON_ERROR(uart_param_config(PORT, &cfg), TAG, "params");
    ESP_RETURN_ON_ERROR(uart_set_pin(PORT, FP_CFG_DEVICE_GPIO_GPS_UART_TX, FP_CFG_DEVICE_GPIO_GPS_UART_RX,
                                     UART_PIN_NO_CHANGE, UART_PIN_NO_CHANGE),
                        TAG, "pins");
    BaseType_t ok = xTaskCreatePinnedToCore(gps_task, "gps", FP_CFG_DEVICE_TASKS_GPS_STACK_BYTES, NULL,
                                            FP_CFG_DEVICE_TASKS_GPS_PRIORITY, NULL, FP_CFG_DEVICE_TASKS_GPS_CORE);
    ESP_RETURN_ON_FALSE(ok == pdPASS, ESP_ERR_NO_MEM, TAG, "gps_task");
    ESP_LOGI(TAG, "UART%d TX %d RX %d, autobaud over %d rates", FP_CFG_DEVICE_GPS_UART_PORT,
             FP_CFG_DEVICE_GPIO_GPS_UART_TX, FP_CFG_DEVICE_GPIO_GPS_UART_RX, BAUD_COUNT);
    return ESP_OK;
}
