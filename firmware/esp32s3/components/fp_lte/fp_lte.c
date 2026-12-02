/* SIM7600 through esp_modem: AT status in command mode, PPP + HTTPS uploads
 * of the outbox while the phone gateway is gone. */
#include "fp_lte.h"

#include <inttypes.h>
#include <stdio.h>
#include <string.h>
#include <sys/time.h>

#include "driver/gpio.h"
#include "esp_crt_bundle.h"
#include "esp_event.h"
#include "esp_http_client.h"
#include "esp_log.h"
#include "esp_mac.h"
#include "esp_modem_api.h"
#include "esp_netif.h"
#include "esp_netif_sntp.h"
#include "esp_timer.h"
#include "fp_ble.h"
#include "fp_config_gen.h"
#include "fp_outbox.h"
#include "freertos/FreeRTOS.h"
#include "freertos/event_groups.h"
#include "freertos/semphr.h"
#include "freertos/task.h"
#include "pb_decode.h"
#include "pb_encode.h"

#define CFG(x) FP_CFG_DEVICE_LTE_##x
#define AT_OUT 128 /* CONFIG_ESP_MODEM_C_API_STR_MAX */
#define GOT_IP BIT0
#define VALID_EPOCH_S 1700000000LL /* the wall clock is set once it is past 2023 */

#ifndef FP_INGEST_TOKEN
#define FP_INGEST_TOKEN "" /* build without a token: LTE status only, no uploads */
#endif

static const char *TAG = "fp_lte";

static SemaphoreHandle_t s_lock;
static fp_lte_status_t s_st = {.pwrkey_gpio = -1};
static esp_modem_dce_t *s_dce;
static esp_netif_t *s_ppp;
static EventGroupHandle_t s_events;

static void publish(const fp_lte_status_t *st)
{
    xSemaphoreTake(s_lock, portMAX_DELAY);
    s_st = *st;
    xSemaphoreGive(s_lock);
}

static int64_t uptime_ms(void) { return esp_timer_get_time() / 1000; }

static void on_ip(void *arg, esp_event_base_t base, int32_t id, void *data)
{
    (void)arg;
    (void)base;
    if (id == IP_EVENT_PPP_GOT_IP) {
        const ip_event_got_ip_t *e = data;
        ESP_LOGI(TAG, "PPP up: " IPSTR, IP2STR(&e->ip_info.ip));
        xSemaphoreTake(s_lock, portMAX_DELAY);
        snprintf(s_st.ip, sizeof s_st.ip, IPSTR, IP2STR(&e->ip_info.ip));
        xSemaphoreGive(s_lock);
        xEventGroupSetBits(s_events, GOT_IP);
    } else if (id == IP_EVENT_PPP_LOST_IP) {
        ESP_LOGW(TAG, "PPP lost");
        xEventGroupClearBits(s_events, GOT_IP);
    }
}

static bool power_on(fp_lte_status_t *st)
{
    if (esp_modem_sync(s_dce) == ESP_OK) {
        return true;
    }
    const int lines[] = {FP_CFG_DEVICE_GPIO_LTE_CTL_A, FP_CFG_DEVICE_GPIO_LTE_CTL_B};
    for (int i = 0; i < 2; i++) {
        ESP_LOGI(TAG, "no answer: PWRKEY pulse on GPIO%d", lines[i]);
        gpio_set_level(lines[i], 1); /* the HAT's transistor pulls PWRKEY low */
        vTaskDelay(pdMS_TO_TICKS(CFG(PWRKEY_PULSE_MS)));
        gpio_set_level(lines[i], 0);
        int64_t until = uptime_ms() + CFG(BOOT_WAIT_MS);
        while (uptime_ms() < until) {
            if (esp_modem_sync(s_dce) == ESP_OK) {
                st->pwrkey_gpio = lines[i];
                return true;
            }
            vTaskDelay(pdMS_TO_TICKS(CFG(AT_TIMEOUT_MS)));
        }
    }
    return false;
}

static void refresh(fp_lte_status_t *st)
{
    char out[AT_OUT];
    if (esp_modem_get_module_name(s_dce, out) == ESP_OK) strlcpy(st->model, out, sizeof st->model);
    if (esp_modem_get_imei(s_dce, out) == ESP_OK) strlcpy(st->imei, out, sizeof st->imei);
    bool pin_ok = false;
    st->sim_ready = esp_modem_read_pin(s_dce, &pin_ok) == ESP_OK && pin_ok;
    int rssi = 99, ber = 0;
    if (esp_modem_get_signal_quality(s_dce, &rssi, &ber) == ESP_OK) {
        st->rssi_dbm = (rssi >= 0 && rssi <= 31) ? -113 + 2 * rssi : 0;
    }
    int act = 0;
    st->registered = esp_modem_get_operator_name(s_dce, out, &act) == ESP_OK && out[0] != 0;
    strlcpy(st->operator_name, st->registered ? out : "", sizeof st->operator_name);
    ESP_LOGI(TAG, "%s | SIM %s | signal %d dBm | %s", st->model, st->sim_ready ? "ready" : "NOT READY",
             st->rssi_dbm, st->registered ? "registered" : "not registered");
}

static bool data_on(void)
{
    if (esp_modem_set_mode(s_dce, ESP_MODEM_MODE_DATA) != ESP_OK) {
        ESP_LOGW(TAG, "data mode refused");
        return false;
    }
    EventBits_t b = xEventGroupWaitBits(s_events, GOT_IP, pdFALSE, pdFALSE, pdMS_TO_TICKS(CFG(HTTP_TIMEOUT_MS)));
    if (!(b & GOT_IP)) {
        ESP_LOGW(TAG, "no IP over PPP");
        esp_modem_set_mode(s_dce, ESP_MODEM_MODE_COMMAND);
        return false;
    }
    struct timeval tv;
    gettimeofday(&tv, NULL);
    if (tv.tv_sec < VALID_EPOCH_S) {
        esp_sntp_config_t sc = ESP_NETIF_SNTP_DEFAULT_CONFIG(CFG(NTP_SERVER));
        esp_netif_sntp_init(&sc);
        esp_err_t err = esp_netif_sntp_sync_wait(pdMS_TO_TICKS(CFG(TIME_SYNC_TIMEOUT_MS)));
        esp_netif_sntp_deinit();
        if (err != ESP_OK) {
            ESP_LOGW(TAG, "no wall clock (NTP): uploads wait");
        }
    }
    return true;
}

static void data_off(void)
{
    esp_modem_set_mode(s_dce, ESP_MODEM_MODE_COMMAND);
    xEventGroupClearBits(s_events, GOT_IP);
    ESP_LOGI(TAG, "phone back: PPP closed");
}

/* TelemetryBatch by hand (nanopb skips it): the outbox records are already
 * encoded and go in as they are. */
static bool put_records(pb_ostream_t *out, fp_outbox_kind_t kind, uint32_t field, int *budget, uint8_t *rec,
                        uint16_t cap)
{
    for (uint32_t i = 0; *budget > 0; i++) {
        uint32_t seq;
        uint16_t len;
        if (!fp_outbox_get(kind, i, &seq, rec, cap, &len)) {
            break;
        }
        if (!pb_encode_tag(out, PB_WT_STRING, field) || !pb_encode_string(out, rec, len)) {
            return false;
        }
        (*budget)--;
    }
    return true;
}

static size_t encode_batch(uint8_t *buf, size_t cap, int *records)
{
    uint8_t mac[6] = {0};
    esp_efuse_mac_get_default(mac);
    char device_id[24];
    snprintf(device_id, sizeof device_id, "%s%02x%02x%02x%02x%02x%02x", FP_CFG_DEVICE_IDENTITY_DEVICE_ID_PREFIX,
             mac[0], mac[1], mac[2], mac[3], mac[4], mac[5]);
    struct timeval tv;
    gettimeofday(&tv, NULL);
    int64_t offset = (int64_t)tv.tv_sec * 1000 + tv.tv_usec / 1000 - uptime_ms();
    static uint8_t rec[fleetpulse_v1_Summary_size > fleetpulse_v1_Event_size ? fleetpulse_v1_Summary_size
                                                                               : fleetpulse_v1_Event_size];
    pb_ostream_t out = pb_ostream_from_buffer(buf, cap);
    int budget = CFG(BATCH_MAX_RECORDS);
    bool ok = pb_encode_tag(&out, PB_WT_STRING, 1) && pb_encode_string(&out, (const uint8_t *)device_id, strlen(device_id)) &&
              pb_encode_tag(&out, PB_WT_VARINT, 3) && pb_encode_varint(&out, (uint64_t)offset) &&
              pb_encode_tag(&out, PB_WT_VARINT, 4) && pb_encode_varint(&out, fp_outbox_seq_epoch()) &&
              pb_encode_tag(&out, PB_WT_STRING, 7) && pb_encode_string(&out, (const uint8_t *)"lte", 3) &&
              pb_encode_tag(&out, PB_WT_VARINT, 8) && pb_encode_varint(&out, fp_outbox_boot_id()) &&
              put_records(&out, FP_OUTBOX_EVENT, 6, &budget, rec, sizeof rec) &&
              put_records(&out, FP_OUTBOX_SUMMARY, 5, &budget, rec, sizeof rec);
    *records = CFG(BATCH_MAX_RECORDS) - budget;
    return ok ? out.bytes_written : 0;
}

/* IngestAck: acked_event_seq = 1, acked_summary_seq = 2 (varints). */
static bool decode_ack(const uint8_t *buf, size_t len, uint32_t *events, uint32_t *summaries)
{
    pb_istream_t in = pb_istream_from_buffer(buf, len);
    *events = *summaries = 0;
    while (in.bytes_left) {
        pb_wire_type_t wt;
        uint32_t tag;
        bool eof;
        if (!pb_decode_tag(&in, &wt, &tag, &eof)) {
            return eof;
        }
        uint64_t v = 0;
        if (wt != PB_WT_VARINT) {
            if (!pb_skip_field(&in, wt)) return false;
            continue;
        }
        if (!pb_decode_varint(&in, &v)) return false;
        if (tag == 1) *events = (uint32_t)v;
        if (tag == 2) *summaries = (uint32_t)v;
    }
    return true;
}

static void upload(fp_lte_status_t *st)
{
    struct timeval tv;
    gettimeofday(&tv, NULL);
    if (tv.tv_sec < VALID_EPOCH_S || FP_INGEST_TOKEN[0] == 0) {
        return;
    }
    size_t cap = (size_t)CFG(BATCH_MAX_RECORDS) * (fleetpulse_v1_Summary_size + 4) + 128;
    uint8_t *buf = malloc(cap);
    if (buf == NULL) {
        return;
    }
    int records = 0;
    size_t len = encode_batch(buf, cap, &records);
    if (len == 0 || records == 0) {
        free(buf);
        return;
    }
    char url[128];
    snprintf(url, sizeof url, "%s%s", CFG(API_BASE_URL), FP_CFG_GATEWAY_API_INGEST_PATH);
    esp_http_client_config_t hc = {
        .url = url,
        .method = HTTP_METHOD_POST,
        .timeout_ms = CFG(HTTP_TIMEOUT_MS),
        .crt_bundle_attach = esp_crt_bundle_attach,
    };
    esp_http_client_handle_t c = esp_http_client_init(&hc);
    esp_http_client_set_header(c, "Content-Type", "application/x-protobuf");
    esp_http_client_set_header(c, "Authorization", "Bearer " FP_INGEST_TOKEN);
    esp_err_t err = esp_http_client_open(c, (int)len);
    int status = 0;
    if (err == ESP_OK && esp_http_client_write(c, (const char *)buf, (int)len) == (int)len) {
        esp_http_client_fetch_headers(c);
        status = esp_http_client_get_status_code(c);
        uint8_t ack[32];
        int n = esp_http_client_read_response(c, (char *)ack, sizeof ack);
        uint32_t ev = 0, su = 0;
        if (status == 202 && n >= 0 && decode_ack(ack, (size_t)n, &ev, &su)) {
            fp_outbox_ack(ev, su);
            st->batches_sent++;
            st->records_acked += (uint32_t)records;
            ESP_LOGI(TAG, "uploaded %d records over LTE: acked events %" PRIu32 ", summaries %" PRIu32, records, ev,
                     su);
        }
    }
    if (status != 202) {
        st->upload_errors++;
        ESP_LOGW(TAG, "upload: %s, HTTP %d", esp_err_to_name(err), status);
    }
    esp_http_client_cleanup(c);
    free(buf);
}

static void task(void *arg)
{
    (void)arg;
    fp_lte_status_t st = {.pwrkey_gpio = -1};
    st.answering = power_on(&st);
    if (!st.answering) {
        ESP_LOGW(TAG, "modem does not answer: check 5 V, GND, TX/RX (S3 TX -> HAT pin 8, RX <- pin 10), UART jumpers");
    } else {
        refresh(&st);
    }
    publish(&st);
    int64_t phone_seen = uptime_ms(), last_status = uptime_ms(), last_upload = 0;
    for (;;) {
        vTaskDelay(pdMS_TO_TICKS(1000));
        int64_t now = uptime_ms();
        if (fp_ble_phone_linked()) {
            phone_seen = now;
            if (st.data) {
                data_off();
                st.data = false;
            }
        } else if (st.answering && !st.data && now - phone_seen >= CFG(FALLBACK_AFTER_MS)) {
            ESP_LOGI(TAG, "no phone gateway for %d s: uploading over LTE", CFG(FALLBACK_AFTER_MS) / 1000);
            st.data = data_on();
        }
        if (st.data && now - last_upload >= CFG(UPLOAD_PERIOD_MS)) {
            last_upload = now;
            upload(&st);
        }
        if (!st.data && st.answering && now - last_status >= CFG(STATUS_PERIOD_MS)) {
            last_status = now;
            refresh(&st);
        }
        if (!st.answering && now - last_status >= CFG(STATUS_PERIOD_MS)) {
            last_status = now;
            st.answering = power_on(&st);
        }
        xSemaphoreTake(s_lock, portMAX_DELAY);
        char ip[16];
        strlcpy(ip, s_st.ip, sizeof ip);
        xSemaphoreGive(s_lock);
        strlcpy(st.ip, st.data ? ip : "", sizeof st.ip);
        publish(&st);
    }
}

esp_err_t fp_lte_start(void)
{
    if (!CFG(ENABLED)) {
        return ESP_OK;
    }
    s_lock = xSemaphoreCreateMutex();
    s_events = xEventGroupCreate();
    esp_err_t err = esp_netif_init();
    if (err != ESP_OK && err != ESP_ERR_INVALID_STATE) return err;
    err = esp_event_loop_create_default();
    if (err != ESP_OK && err != ESP_ERR_INVALID_STATE) return err;
    ESP_ERROR_CHECK(esp_event_handler_register(IP_EVENT, ESP_EVENT_ANY_ID, on_ip, NULL));

    /* control lines idle low: the HAT's transistors off (PWRKEY released, no flight mode) */
    const gpio_config_t io = {
        .pin_bit_mask = (1ULL << FP_CFG_DEVICE_GPIO_LTE_CTL_A) | (1ULL << FP_CFG_DEVICE_GPIO_LTE_CTL_B),
        .mode = GPIO_MODE_OUTPUT,
    };
    gpio_config(&io);
    gpio_set_level(FP_CFG_DEVICE_GPIO_LTE_CTL_A, 0);
    gpio_set_level(FP_CFG_DEVICE_GPIO_LTE_CTL_B, 0);

    esp_modem_dte_config_t dte = ESP_MODEM_DTE_DEFAULT_CONFIG();
    dte.uart_config.port_num = CFG(UART_NUM);
    dte.uart_config.baud_rate = CFG(BAUD);
    dte.uart_config.tx_io_num = FP_CFG_DEVICE_GPIO_LTE_UART_TX;
    dte.uart_config.rx_io_num = FP_CFG_DEVICE_GPIO_LTE_UART_RX;
    dte.uart_config.rts_io_num = UART_PIN_NO_CHANGE;
    dte.uart_config.cts_io_num = UART_PIN_NO_CHANGE;
    dte.uart_config.flow_control = ESP_MODEM_FLOW_CONTROL_NONE;
    esp_modem_dce_config_t dce = ESP_MODEM_DCE_DEFAULT_CONFIG(CFG(APN));
    esp_netif_config_t ppp = ESP_NETIF_DEFAULT_PPP();
    s_ppp = esp_netif_new(&ppp);
    s_dce = esp_modem_new_dev(ESP_MODEM_DCE_SIM7600, &dte, &dce, s_ppp);
    if (s_dce == NULL) {
        return ESP_FAIL;
    }
    BaseType_t ok = xTaskCreatePinnedToCore(task, "lte", FP_CFG_DEVICE_TASKS_LTE_STACK_BYTES, NULL,
                                            FP_CFG_DEVICE_TASKS_LTE_PRIORITY, NULL, FP_CFG_DEVICE_TASKS_LTE_CORE);
    return ok == pdPASS ? ESP_OK : ESP_ERR_NO_MEM;
}

void fp_lte_status(fp_lte_status_t *out)
{
    if (s_lock == NULL) {
        *out = (fp_lte_status_t){.pwrkey_gpio = -1};
        return;
    }
    xSemaphoreTake(s_lock, portMAX_DELAY);
    *out = s_st;
    xSemaphoreGive(s_lock);
}
