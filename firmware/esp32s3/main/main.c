/*
 * FleetPulse on-board module: start-up and wiring of the components.
 * Components own their behaviour; this file only connects their events.
 */
#include "esp_err.h"
#include "nvs_flash.h"

#include "fp_ble.h"
#include "fp_io.h"

static void on_ble_state(fp_ble_state_t state, void *ctx)
{
    (void)ctx;
    fp_io_led_set_mode(state == FP_BLE_STATE_CONNECTED ? FP_LED_CONNECTED : FP_LED_ADVERTISING);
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
    ESP_ERROR_CHECK(fp_io_start());
    ESP_ERROR_CHECK(fp_ble_start(on_ble_state, NULL));
}
