#include "fp_io.h"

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

static const uint8_t COLOR_ADVERTISING[] = FP_CFG_DEVICE_LED_COLORS_ADVERTISING;
static const uint8_t COLOR_CONNECTED[] = FP_CFG_DEVICE_LED_COLORS_CONNECTED;
_Static_assert(sizeof(COLOR_ADVERTISING) == 3 && sizeof(COLOR_CONNECTED) == 3, "LED colours are [r, g, b]");

static led_strip_handle_t s_strip;
static _Atomic int s_mode = FP_LED_OFF;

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

/* The colour the current mode shows at time now_ms. */
static rgb_t pattern(fp_led_mode_t mode, int64_t now_ms)
{
    switch (mode) {
    case FP_LED_ADVERTISING: {
        bool on = (now_ms % FP_CFG_DEVICE_LED_BLINK_PERIOD_MS) < FP_CFG_DEVICE_LED_BLINK_PERIOD_MS / 2;
        return on ? color(COLOR_ADVERTISING) : (rgb_t){0, 0, 0};
    }
    case FP_LED_CONNECTED:
        return color(COLOR_CONNECTED);
    case FP_LED_OFF:
    default:
        return (rgb_t){0, 0, 0};
    }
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
        rgb_t want = pattern((fp_led_mode_t)atomic_load(&s_mode), now_ms);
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

void fp_io_led_set_mode(fp_led_mode_t mode)
{
    atomic_store(&s_mode, (int)mode);
}
