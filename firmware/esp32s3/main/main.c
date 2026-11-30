/*
 * FleetPulse on-board module: start-up and wiring of the components.
 * Components own their behaviour; this file only connects their events.
 */
#include "esp_err.h"
#include "esp_log.h"
#include "nvs_flash.h"

#include "fp_ble.h"
#include "fp_gps.h"
#include "fp_imu.h"
#include "fp_io.h"

static const char *TAG = "main";

static void on_ble_state(fp_ble_state_t state, void *ctx)
{
    (void)ctx;
    fp_io_led_set_mode(state == FP_BLE_STATE_CONNECTED ? FP_LED_CONNECTED : FP_LED_ADVERTISING);
}

static void on_io(const fp_io_event_t *e, void *ctx)
{
    (void)ctx;
    switch (e->type) {
    case FP_IO_IGNITION:
        ESP_LOGI(TAG, "IGNITION %s", e->on ? "ON" : "OFF");
        break;
    case FP_IO_DEMO:
        ESP_LOGI(TAG, "DEMO %s", e->on ? "ON" : "OFF");
        break;
    case FP_IO_BUTTON_PRESS:
        ESP_LOGI(TAG, "CAL pressed");
        break;
    case FP_IO_BUTTON_RELEASE:
        ESP_LOGI(TAG, "CAL released after %lu ms", (unsigned long)e->held_ms);
        break;
    }
}

static void nvs_init(void)
{
    esp_err_t err = nvs_flash_init();
    if (err == ESP_ERR_NVS_NO_FREE_PAGES || err == ESP_ERR_NVS_NEW_VERSION_FOUND) {
        /* A layout change: start over; seq_epoch is regenerated (ТЗ §6.10). */
        ESP_ERROR_CHECK(nvs_flash_erase());
        err = nvs_flash_init();
    }
    ESP_ERROR_CHECK(err);
}

void app_main(void)
{
    nvs_init();
    ESP_ERROR_CHECK(fp_io_start(on_io, NULL));
    /* Without the IMU the module stays reachable over BLE: report, go on. */
    esp_err_t err = fp_imu_start(NULL, NULL);
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "IMU unavailable: %s", esp_err_to_name(err));
    }
    err = fp_gps_start();
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "GPS unavailable: %s", esp_err_to_name(err));
    }
    ESP_ERROR_CHECK(fp_ble_start(on_ble_state, NULL));
}
