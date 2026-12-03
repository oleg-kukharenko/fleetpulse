/*
 * FleetPulse on-board module: start-up and wiring of the components.
 * Components own their behaviour; this file only connects their events.
 */
#include "esp_err.h"
#include "esp_log.h"
#include "nvs_flash.h"

#include "fp_ble.h"
#include "fp_lte.h"
#include "fp_config_gen.h"
#include "fp_control.h"
#include "fp_gps.h"
#include "fp_imu.h"
#include "fp_io.h"
#include "fp_motion.h"
#include "fp_outbox.h"
#include "fp_telemetry.h"

static const char *TAG = "main";

static const char *const EVENT_NAMES[] = {
    [DET_HARSH_BRAKING] = "HARSH_BRAKING",
    [DET_HARSH_ACCEL] = "HARSH_ACCEL",
    [DET_HARSH_CORNERING] = "HARSH_CORNERING",
    [DET_IMPACT] = "IMPACT",
};

static void on_ble_state(fp_ble_state_t state, void *ctx)
{
    (void)ctx;
    fp_io_led_set_ble(state == FP_BLE_STATE_CONNECTED ? FP_LED_BLE_CONNECTED : FP_LED_BLE_ADVERTISING);
}

/* CAL button (spec §6.7): hold 2..7 s -> level calibration, >= 8 s -> reset,
 * short press -> show the calibration state. */
static void on_button_release(uint32_t held_ms)
{
    if (held_ms >= FP_CFG_DEVICE_CALIBRATION_BUTTON_RESET_HOLD_MS) {
        ESP_LOGI(TAG, "CAL held %lu ms: reset calibration", (unsigned long)held_ms);
        fp_motion_reset_calibration();
        fp_io_led_set_calibrated(false);
    } else if (held_ms >= FP_CFG_DEVICE_CALIBRATION_BUTTON_LEVEL_HOLD_MS &&
               held_ms <= FP_CFG_DEVICE_CALIBRATION_BUTTON_LEVEL_HOLD_MAX_MS) {
        ESP_LOGI(TAG, "CAL held %lu ms: level calibration, keep the module still", (unsigned long)held_ms);
        fp_motion_calibrate_level();
    } else {
        fp_io_led_flash(fp_motion_calibrated() ? FP_LED_FLASH_CALIBRATED : FP_LED_FLASH_CALIBRATION_FAILED);
    }
}

static void on_io(const fp_io_event_t *e, void *ctx)
{
    (void)ctx;
    switch (e->type) {
    case FP_IO_IGNITION:
        fp_telemetry_dip_ignition(e->on);
        break;
    case FP_IO_DEMO:
        ESP_LOGI(TAG, "DEMO %s", e->on ? "ON" : "OFF");
        break;
    case FP_IO_BUTTON_PRESS:
        break;
    case FP_IO_BUTTON_RELEASE:
        on_button_release(e->held_ms);
        break;
    }
}

static void on_motion_event(const det_event_t *e, void *ctx)
{
    (void)ctx;
    ESP_LOGI(TAG, "%s %s", EVENT_NAMES[e->type], e->severity == DET_CRITICAL ? "CRITICAL" : "WARN");
    fp_telemetry_detection(e);
    fp_io_led_flash(FP_LED_FLASH_EVENT);
}

static void on_calibration(calib_result_t r, void *ctx)
{
    (void)ctx;
    fp_telemetry_calibration(r);
    fp_io_led_set_calibrated(fp_motion_calibrated());
    fp_io_led_flash(r == CALIB_OK ? FP_LED_FLASH_CALIBRATED : FP_LED_FLASH_CALIBRATION_FAILED);
}

static void on_outbox(fp_outbox_kind_t kind, uint32_t seq, const uint8_t *data, uint16_t len, void *ctx)
{
    (void)kind;
    (void)seq;
    (void)data;
    (void)len;
    (void)ctx;
    fp_ble_outbox_changed();
}

static void nvs_init(void)
{
    esp_err_t err = nvs_flash_init();
    if (err == ESP_ERR_NVS_NO_FREE_PAGES || err == ESP_ERR_NVS_NEW_VERSION_FOUND) {
        /* A layout change: start over; seq_epoch is regenerated (spec §6.10). */
        ESP_ERROR_CHECK(nvs_flash_erase());
        err = nvs_flash_init();
    }
    ESP_ERROR_CHECK(err);
}

/* Optional parts (IMU, GPS): without them the module stays reachable over
 * BLE, so a failure is reported and the start goes on. */
static void start_optional(const char *what, esp_err_t err)
{
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "%s unavailable: %s", what, esp_err_to_name(err));
    }
}

void app_main(void)
{
    nvs_init();
    /* Order: storage first, so that DEVICE_BOOT is the first event of the
     * boot and no report (e.g. the switch positions at start) is lost. */
    ESP_ERROR_CHECK(fp_outbox_start());
    fp_outbox_set_listener(on_outbox, NULL);
    const fp_motion_callbacks_t motion = {.on_event = on_motion_event, .on_calibration = on_calibration};
    ESP_ERROR_CHECK(fp_motion_start(&motion));
    ESP_ERROR_CHECK(fp_telemetry_start());
    ESP_ERROR_CHECK(fp_io_start(on_io, NULL));
    fp_io_led_set_calibrated(fp_motion_calibrated());
    start_optional("IMU", fp_imu_start(fp_motion_imu_sink, NULL));
    start_optional("GPS", fp_gps_start());

    const fp_ble_callbacks_t ble = {
        .on_state = on_ble_state,
        .device_info = fp_control_device_info,
        .on_command = fp_control_command,
    };
    ESP_ERROR_CHECK(fp_ble_start(&ble));
    esp_err_t lte = fp_lte_start(); /* second uplink: a missing modem must not stop the module */
    if (lte != ESP_OK) {
        ESP_LOGE("main", "LTE: %s", esp_err_to_name(lte));
    }
}
