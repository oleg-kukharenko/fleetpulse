#include "fp_io.h"

#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#include "esp_check.h"
#include "esp_log.h"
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
        rgb_t want = pattern((fp_led_mode_t)atomic_load(&s_mode), esp_timer_get_time() / 1000);
        if (first || memcmp(&want, &shown, sizeof want) != 0) {
            if (show(want) == ESP_OK) {
                shown = want;
                first = false;
            }
        }
        vTaskDelayUntil(&wake, pdMS_TO_TICKS(FP_CFG_DEVICE_IO_POLL_PERIOD_MS));
    }
}

esp_err_t fp_io_start(void)
{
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
    ESP_LOGI(TAG, "status LED on GPIO %d", FP_CFG_DEVICE_GPIO_STATUS_LED);
    return ESP_OK;
}

void fp_io_led_set_mode(fp_led_mode_t mode)
{
    atomic_store(&s_mode, (int)mode);
}
