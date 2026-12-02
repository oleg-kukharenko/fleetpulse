/* SIM7600 over UART: power-on, identification and network status by AT. */
#include "fp_lte.h"

#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "driver/gpio.h"
#include "driver/uart.h"
#include "esp_log.h"
#include "fp_config_gen.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "freertos/task.h"

#define CFG(x) FP_CFG_DEVICE_LTE_##x
#define RX_BUF 1024

static const char *TAG = "fp_lte";

static SemaphoreHandle_t s_lock;
static fp_lte_status_t s_st = {.pwrkey_gpio = -1};

/* Sends one AT command and collects the answer up to OK / ERROR or the
 * timeout. Returns true on OK; the reply (without echo) is in out. */
static bool at(const char *cmd, char *out, size_t cap, uint32_t timeout_ms)
{
    uart_flush_input(CFG(UART_NUM));
    uart_write_bytes(CFG(UART_NUM), cmd, strlen(cmd));
    uart_write_bytes(CFG(UART_NUM), "\r", 1);
    size_t n = 0;
    TickType_t start = xTaskGetTickCount();
    out[0] = 0;
    while (xTaskGetTickCount() - start < pdMS_TO_TICKS(timeout_ms) && n + 1 < cap) {
        int r = uart_read_bytes(CFG(UART_NUM), (uint8_t *)out + n, cap - 1 - n, pdMS_TO_TICKS(20));
        if (r > 0) {
            n += (size_t)r;
            out[n] = 0;
            if (strstr(out, "\r\nOK\r\n") || strstr(out, "ERROR")) {
                break;
            }
        }
    }
    return strstr(out, "\r\nOK\r\n") != NULL;
}

/* The first line of an answer after the given prefix ("" = first non-echo line). */
static void field(const char *reply, const char *prefix, char *dst, size_t cap)
{
    dst[0] = 0;
    const char *p = reply;
    while ((p = strstr(p, "\r\n")) != NULL) {
        p += 2;
        if (*p == '\r' || *p == 0) {
            continue;
        }
        if (strncmp(p, "OK", 2) == 0 || strncmp(p, "AT", 2) == 0) {
            continue;
        }
        if (prefix[0] && strncmp(p, prefix, strlen(prefix)) != 0) {
            continue;
        }
        p += strlen(prefix);
        while (*p == ' ') {
            p++;
        }
        size_t k = 0;
        while (p[k] && p[k] != '\r' && k + 1 < cap) {
            dst[k] = p[k];
            k++;
        }
        dst[k] = 0;
        return;
    }
}

static bool probe(void)
{
    char buf[64];
    for (int i = 0; i < CFG(PROBE_ATTEMPTS); i++) {
        if (at("AT", buf, sizeof buf, CFG(AT_TIMEOUT_MS))) {
            return true;
        }
    }
    return false;
}

static bool power_on_with(int gpio)
{
    ESP_LOGI(TAG, "no answer: PWRKEY pulse on GPIO%d", gpio);
    gpio_set_level(gpio, 1); /* the HAT's transistor pulls PWRKEY low */
    vTaskDelay(pdMS_TO_TICKS(CFG(PWRKEY_PULSE_MS)));
    gpio_set_level(gpio, 0);
    TickType_t start = xTaskGetTickCount();
    while (xTaskGetTickCount() - start < pdMS_TO_TICKS(CFG(BOOT_WAIT_MS))) {
        char buf[64];
        if (at("AT", buf, sizeof buf, CFG(AT_TIMEOUT_MS))) {
            return true;
        }
    }
    return false;
}

static void refresh(fp_lte_status_t *st)
{
    char r[RX_BUF];
    at("ATE0", r, sizeof r, CFG(AT_TIMEOUT_MS));
    if (at("AT+CGMM", r, sizeof r, CFG(AT_TIMEOUT_MS))) field(r, "", st->model, sizeof st->model);
    if (at("AT+CGMR", r, sizeof r, CFG(AT_TIMEOUT_MS))) field(r, "+CGMR:", st->revision, sizeof st->revision);
    if (at("AT+CGSN", r, sizeof r, CFG(AT_TIMEOUT_MS))) field(r, "", st->imei, sizeof st->imei);
    at("AT+CPIN?", r, sizeof r, CFG(AT_TIMEOUT_MS));
    field(r, "+CPIN:", st->sim, sizeof st->sim);
    if (!st->sim[0]) field(r, "+CME ERROR:", st->sim, sizeof st->sim);
    char v[32];
    if (at("AT+CSQ", r, sizeof r, CFG(AT_TIMEOUT_MS))) {
        field(r, "+CSQ:", v, sizeof v);
        int q = atoi(v); /* 0..31 -> -113..-51 dBm, 99 unknown */
        st->rssi_dbm = (q >= 0 && q <= 31) ? -113 + 2 * q : 0;
    }
    st->registered = false;
    const char *reg[] = {"AT+CEREG?", "AT+CREG?"};
    const char *pre[] = {"+CEREG:", "+CREG:"};
    for (int i = 0; i < 2 && !st->registered; i++) {
        if (at(reg[i], r, sizeof r, CFG(AT_TIMEOUT_MS))) {
            field(r, pre[i], v, sizeof v);
            const char *comma = strchr(v, ',');
            int stat = comma ? atoi(comma + 1) : -1;
            st->registered = stat == 1 || stat == 5; /* home, roaming */
        }
    }
    st->operator_name[0] = st->access_tech[0] = 0;
    if (at("AT+COPS?", r, sizeof r, CFG(AT_TIMEOUT_MS))) {
        field(r, "+COPS:", v, sizeof v);
        const char *q1 = strchr(v, '"');
        const char *q2 = q1 ? strchr(q1 + 1, '"') : NULL;
        if (q1 && q2) {
            size_t n = (size_t)(q2 - q1 - 1) < sizeof st->operator_name - 1 ? (size_t)(q2 - q1 - 1)
                                                                             : sizeof st->operator_name - 1;
            memcpy(st->operator_name, q1 + 1, n);
            st->operator_name[n] = 0;
            int act = atoi(q2 + 2); /* 0 GSM, 2 UTRAN, 7 E-UTRAN */
            strcpy(st->access_tech, act == 7 ? "LTE" : act == 2 ? "WCDMA" : act == 0 ? "GSM" : "?");
        }
    }
}

static void task(void *arg)
{
    (void)arg;
    fp_lte_status_t st = {.pwrkey_gpio = -1};
    bool on = probe();
    if (!on) {
        const int lines[] = {FP_CFG_DEVICE_GPIO_LTE_CTL_A, FP_CFG_DEVICE_GPIO_LTE_CTL_B};
        for (int i = 0; i < 2 && !on; i++) {
            on = power_on_with(lines[i]);
            if (on) st.pwrkey_gpio = lines[i];
        }
    }
    st.answering = on;
    if (!on) {
        ESP_LOGW(TAG, "modem does not answer: check 5 V, GND, TX/RX (S3 TX -> HAT pin 8, RX <- pin 10), UART jumpers");
    }
    for (;;) {
        if (st.answering) {
            refresh(&st);
            ESP_LOGI(TAG, "%s %s IMEI %s | SIM %s | signal %d dBm | %s %s %s", st.model, st.revision, st.imei, st.sim,
                     st.rssi_dbm, st.registered ? "registered" : "not registered", st.operator_name, st.access_tech);
        } else {
            st.answering = probe();
        }
        xSemaphoreTake(s_lock, portMAX_DELAY);
        s_st = st;
        xSemaphoreGive(s_lock);
        vTaskDelay(pdMS_TO_TICKS(CFG(STATUS_PERIOD_MS)));
    }
}

esp_err_t fp_lte_start(void)
{
    if (!CFG(ENABLED)) {
        return ESP_OK;
    }
    s_lock = xSemaphoreCreateMutex();
    const uart_config_t uc = {
        .baud_rate = CFG(BAUD),
        .data_bits = UART_DATA_8_BITS,
        .parity = UART_PARITY_DISABLE,
        .stop_bits = UART_STOP_BITS_1,
        .flow_ctrl = UART_HW_FLOWCTRL_DISABLE,
        .source_clk = UART_SCLK_DEFAULT,
    };
    esp_err_t err = uart_driver_install(CFG(UART_NUM), RX_BUF * 2, 0, 0, NULL, 0);
    if (err == ESP_OK) err = uart_param_config(CFG(UART_NUM), &uc);
    if (err == ESP_OK)
        err = uart_set_pin(CFG(UART_NUM), FP_CFG_DEVICE_GPIO_LTE_UART_TX, FP_CFG_DEVICE_GPIO_LTE_UART_RX,
                           UART_PIN_NO_CHANGE, UART_PIN_NO_CHANGE);
    if (err != ESP_OK) {
        return err;
    }
    /* control lines idle low: the HAT's transistors off (PWRKEY released, no flight mode) */
    const gpio_config_t io = {
        .pin_bit_mask = (1ULL << FP_CFG_DEVICE_GPIO_LTE_CTL_A) | (1ULL << FP_CFG_DEVICE_GPIO_LTE_CTL_B),
        .mode = GPIO_MODE_OUTPUT,
    };
    gpio_config(&io);
    gpio_set_level(FP_CFG_DEVICE_GPIO_LTE_CTL_A, 0);
    gpio_set_level(FP_CFG_DEVICE_GPIO_LTE_CTL_B, 0);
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
