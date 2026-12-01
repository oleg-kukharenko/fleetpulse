#include "fp_io.h"

#include <math.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#include "esp_check.h"
#include "esp_log.h"
#include "esp_rom_sys.h"
#include "driver/gpio.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "led_strip.h"

#include "fp_config_gen.h"

static const char *TAG = "fp_io";

typedef struct {
    uint8_t r, g, b;
} rgb_t;

#define RGB(name) static const uint8_t name[3]
RGB(COLOR_ADVERTISING) = FP_CFG_DEVICE_LED_COLORS_ADVERTISING;
RGB(COLOR_CONNECTED) = FP_CFG_DEVICE_LED_COLORS_CONNECTED;
RGB(COLOR_IN_TRIP) = FP_CFG_DEVICE_LED_COLORS_IN_TRIP;
RGB(COLOR_EVENT) = FP_CFG_DEVICE_LED_COLORS_EVENT;
RGB(COLOR_UNCALIBRATED) = FP_CFG_DEVICE_LED_COLORS_UNCALIBRATED;
RGB(COLOR_DEMO) = FP_CFG_DEVICE_LED_COLORS_DEMO;
RGB(COLOR_CALIBRATED) = FP_CFG_DEVICE_LED_COLORS_CALIBRATED;

static led_strip_handle_t s_strip;
static _Atomic int s_ble = FP_LED_BLE_ADVERTISING;
static _Atomic bool s_calibrated, s_in_trip;
static _Atomic int s_flash_kind;
static _Atomic int64_t s_flash_start_ms; /* 0: no flash running */

/* Debounced inputs: a level counts after debounce_samples equal polls. */
typedef struct {
    gpio_num_t pin;
    bool stable;      /* debounced, true = active */
    bool candidate;
    uint32_t same;    /* consecutive polls equal to candidate */
} input_t;

enum { IN_IGNITION, IN_DEMO, IN_BUTTON, IN_COUNT };
static input_t s_in[IN_COUNT] = {
    [IN_IGNITION] = {.pin = FP_CFG_DEVICE_GPIO_DIP_IGNITION},
    [IN_DEMO] = {.pin = FP_CFG_DEVICE_GPIO_DIP_DEMO},
    [IN_BUTTON] = {.pin = FP_CFG_DEVICE_GPIO_BUTTON_CAL},
};
static _Atomic bool s_ignition, s_demo;
static fp_io_event_cb_t s_on_event;
static void *s_ctx;
static bool s_button_armed;    /* seen released at least once */
static int64_t s_button_down_ms;

static bool active(gpio_num_t pin)
{
    bool high = gpio_get_level(pin) != 0;
    return FP_CFG_DEVICE_GPIO_INPUTS_ACTIVE_LOW ? !high : high;
}

/* Returns true when the debounced state changed. */
static bool debounce(input_t *in)
{
    bool level = active(in->pin);
    if (level != in->candidate) {
        in->candidate = level;
        in->same = 1;
        return false;
    }
    if (in->same < FP_CFG_DEVICE_IO_DEBOUNCE_SAMPLES) {
        in->same++;
    }
    if (in->same >= FP_CFG_DEVICE_IO_DEBOUNCE_SAMPLES && in->stable != level) {
        in->stable = level;
        return true;
    }
    return false;
}

static void emit(fp_io_event_type_t type, bool on, uint32_t held_ms)
{
    if (s_on_event) {
        fp_io_event_t e = {.type = type, .on = on, .held_ms = held_ms};
        s_on_event(&e, s_ctx);
    }
}

static void poll_inputs(int64_t now_ms)
{
    if (debounce(&s_in[IN_IGNITION])) {
        atomic_store(&s_ignition, s_in[IN_IGNITION].stable);
        emit(FP_IO_IGNITION, s_in[IN_IGNITION].stable, 0);
    }
    if (debounce(&s_in[IN_DEMO])) {
        atomic_store(&s_demo, s_in[IN_DEMO].stable);
        emit(FP_IO_DEMO, s_in[IN_DEMO].stable, 0);
    }
    if (debounce(&s_in[IN_BUTTON])) {
        bool down = s_in[IN_BUTTON].stable;
        if (!down && !s_button_armed) {
            s_button_armed = true; /* released after being held at start */
            ESP_LOGI(TAG, "CAL button released: armed");
        } else if (s_button_armed && down) {
            s_button_down_ms = now_ms;
            emit(FP_IO_BUTTON_PRESS, true, 0);
        } else if (s_button_armed && !down) {
            emit(FP_IO_BUTTON_RELEASE, false, (uint32_t)(now_ms - s_button_down_ms));
        }
    }
}

/* Read the inputs once, without debounce, as the starting state. */
static void read_initial_state(void)
{
    for (int i = 0; i < IN_COUNT; i++) {
        s_in[i].stable = s_in[i].candidate = active(s_in[i].pin);
        s_in[i].same = FP_CFG_DEVICE_IO_DEBOUNCE_SAMPLES;
    }
    atomic_store(&s_ignition, s_in[IN_IGNITION].stable);
    atomic_store(&s_demo, s_in[IN_DEMO].stable);
    s_button_armed = !s_in[IN_BUTTON].stable;
    if (!s_button_armed) {
        ESP_LOGW(TAG, "CAL button held at start (GPIO %d): ignored until released", FP_CFG_DEVICE_GPIO_BUTTON_CAL);
    }
}

static esp_err_t inputs_init(void)
{
    uint64_t mask = 0;
    for (int i = 0; i < IN_COUNT; i++) {
        mask |= 1ULL << s_in[i].pin;
    }
    gpio_config_t cfg = {
        .pin_bit_mask = mask,
        .mode = GPIO_MODE_INPUT,
        .pull_up_en = FP_CFG_DEVICE_GPIO_INPUTS_ACTIVE_LOW ? GPIO_PULLUP_ENABLE : GPIO_PULLUP_DISABLE,
        .pull_down_en = FP_CFG_DEVICE_GPIO_INPUTS_ACTIVE_LOW ? GPIO_PULLDOWN_DISABLE : GPIO_PULLDOWN_ENABLE,
        .intr_type = GPIO_INTR_DISABLE,
    };
    ESP_RETURN_ON_ERROR(gpio_config(&cfg), TAG, "inputs");
    esp_rom_delay_us(10); /* let the pulls settle before the first read */
    read_initial_state();
    return ESP_OK;
}

static rgb_t color(const uint8_t c[3])
{
    return (rgb_t){c[0], c[1], c[2]};
}

static const rgb_t OFF = {0, 0, 0};

static rgb_t scale(rgb_t c, float k)
{
    return (rgb_t){(uint8_t)(c.r * k), (uint8_t)(c.g * k), (uint8_t)(c.b * k)};
}

static rgb_t tint(rgb_t c, rgb_t t, int pct)
{
    return (rgb_t){(uint8_t)((c.r * (100 - pct) + t.r * pct) / 100), (uint8_t)((c.g * (100 - pct) + t.g * pct) / 100),
                   (uint8_t)((c.b * (100 - pct) + t.b * pct) / 100)};
}

/* Layer 1: the one-shot flash, while it runs. */
static bool flash_pattern(int64_t now_ms, rgb_t *out)
{
    int64_t start = atomic_load(&s_flash_start_ms);
    if (start == 0) {
        return false;
    }
    fp_led_flash_t kind = (fp_led_flash_t)atomic_load(&s_flash_kind);
    int repeats = kind == FP_LED_FLASH_EVENT ? 1 : FP_CFG_DEVICE_LED_FLASH_REPEATS;
    int64_t phase = (now_ms - start) / FP_CFG_DEVICE_LED_FLASH_MS; /* on, off, on, off, ... */
    if (phase >= 2 * repeats) {
        atomic_compare_exchange_strong(&s_flash_start_ms, &start, 0);
        return false;
    }
    *out = phase % 2 == 0 ? color(kind == FP_LED_FLASH_CALIBRATED ? COLOR_CALIBRATED : COLOR_EVENT) : OFF;
    return true;
}

/* The colour shown at time now_ms (layers: see fp_io.h). */
static rgb_t pattern(int64_t now_ms)
{
    rgb_t c;
    if (flash_pattern(now_ms, &c)) {
        return c;
    }
    if (!atomic_load(&s_calibrated)) {
        c = color(COLOR_UNCALIBRATED);
    } else if (atomic_load(&s_in_trip)) {
        float x = (float)(now_ms % FP_CFG_DEVICE_LED_BREATHE_PERIOD_MS) / FP_CFG_DEVICE_LED_BREATHE_PERIOD_MS;
        c = scale(color(COLOR_IN_TRIP), 0.5f - 0.5f * cosf(2.0f * (float)M_PI * x));
    } else if (atomic_load(&s_ble) == FP_LED_BLE_CONNECTED) {
        c = color(COLOR_CONNECTED);
    } else {
        bool on = (now_ms % FP_CFG_DEVICE_LED_BLINK_PERIOD_MS) < FP_CFG_DEVICE_LED_BLINK_PERIOD_MS / 2;
        c = on ? color(COLOR_ADVERTISING) : OFF;
    }
    if (atomic_load(&s_demo) && (c.r || c.g || c.b)) {
        c = tint(c, color(COLOR_DEMO), FP_CFG_DEVICE_LED_DEMO_TINT_PCT);
    }
    return c;
}

static esp_err_t show(rgb_t c)
{
    for (uint32_t i = 0; i < FP_CFG_DEVICE_LED_PIXELS; i++) {
        ESP_RETURN_ON_ERROR(led_strip_set_pixel(s_strip, i, c.r, c.g, c.b), TAG, "set pixel");
    }
    return led_strip_refresh(s_strip);
}

static void io_task(void *arg)
{
    (void)arg;
    rgb_t shown = {0, 0, 0};
    bool first = true;
    TickType_t wake = xTaskGetTickCount();
    for (;;) {
        int64_t now_ms = esp_timer_get_time() / 1000;
        poll_inputs(now_ms);
        rgb_t want = pattern(now_ms);
        if (first || memcmp(&want, &shown, sizeof want) != 0) {
            if (show(want) == ESP_OK) {
                shown = want;
                first = false;
            }
        }
        vTaskDelayUntil(&wake, pdMS_TO_TICKS(FP_CFG_DEVICE_IO_POLL_PERIOD_MS));
    }
}

esp_err_t fp_io_start(fp_io_event_cb_t on_event, void *ctx)
{
    s_on_event = on_event;
    s_ctx = ctx;
    ESP_RETURN_ON_ERROR(inputs_init(), TAG, "inputs");

    led_strip_config_t strip = {
        .strip_gpio_num = FP_CFG_DEVICE_GPIO_STATUS_LED,
        .max_leds = FP_CFG_DEVICE_LED_PIXELS,
        .led_model = LED_MODEL_WS2812,
        .color_component_format = LED_STRIP_COLOR_COMPONENT_FMT_GRB,
    };
    led_strip_rmt_config_t rmt = {
        .clk_src = RMT_CLK_SRC_DEFAULT,
        .resolution_hz = FP_CFG_DEVICE_LED_RMT_RESOLUTION_HZ,
    };
    ESP_RETURN_ON_ERROR(led_strip_new_rmt_device(&strip, &rmt, &s_strip), TAG, "LED on GPIO %d",
                        FP_CFG_DEVICE_GPIO_STATUS_LED);
    ESP_RETURN_ON_ERROR(led_strip_clear(s_strip), TAG, "clear LED");

    BaseType_t ok = xTaskCreatePinnedToCore(io_task, "io", FP_CFG_DEVICE_TASKS_IO_STACK_BYTES, NULL,
                                            FP_CFG_DEVICE_TASKS_IO_PRIORITY, NULL, FP_CFG_DEVICE_TASKS_IO_CORE);
    ESP_RETURN_ON_FALSE(ok == pdPASS, ESP_ERR_NO_MEM, TAG, "io_task");
    ESP_LOGI(TAG, "status LED on GPIO %d; IGNITION %s, DEMO %s", FP_CFG_DEVICE_GPIO_STATUS_LED,
             s_in[IN_IGNITION].stable ? "ON" : "OFF", s_in[IN_DEMO].stable ? "ON" : "OFF");
    emit(FP_IO_IGNITION, s_in[IN_IGNITION].stable, 0);
    emit(FP_IO_DEMO, s_in[IN_DEMO].stable, 0);
    return ESP_OK;
}

bool fp_io_ignition(void)
{
    return atomic_load(&s_ignition);
}

bool fp_io_demo(void)
{
    return atomic_load(&s_demo);
}

void fp_io_led_set_ble(fp_led_ble_t state)
{
    atomic_store(&s_ble, (int)state);
}

void fp_io_led_set_calibrated(bool calibrated)
{
    atomic_store(&s_calibrated, calibrated);
}

void fp_io_led_set_in_trip(bool in_trip)
{
    atomic_store(&s_in_trip, in_trip);
}

void fp_io_led_flash(fp_led_flash_t flash)
{
    atomic_store(&s_flash_kind, (int)flash);
    int64_t now = esp_timer_get_time() / 1000;
    atomic_store(&s_flash_start_ms, now ? now : 1);
}
