/*
 * fp_io — local I/O of the module: status LED, DIP-1 IGNITION, DIP-2 DEMO,
 * the CAL button (spec §6.7). Pins, polarity and timings: config/device.yaml.
 */
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "esp_err.h"

/*
 * Status LED (spec §6.7) — layers, highest first:
 *   1. one-shot flash: event (red), calibration OK (white xN) / failed (red xN)
 *   2. not calibrated: yellow
 *   3. in trip: green, breathing
 *   4. BLE: advertising (blue, blinking) / connected (blue, steady)
 * DEMO mixes a purple tint into layers 2-4.
 */
typedef enum { FP_LED_BLE_ADVERTISING, FP_LED_BLE_CONNECTED } fp_led_ble_t;
typedef enum { FP_LED_FLASH_EVENT, FP_LED_FLASH_CALIBRATED, FP_LED_FLASH_CALIBRATION_FAILED } fp_led_flash_t;

typedef enum {
    FP_IO_IGNITION,       /* on = DIP-1 ON */
    FP_IO_DEMO,           /* on = DIP-2 ON */
    FP_IO_BUTTON_PRESS,   /* the CAL button went down */
    FP_IO_BUTTON_RELEASE, /* ...and up again after held_ms */
} fp_io_event_type_t;

typedef struct {
    fp_io_event_type_t type;
    bool on;          /* IGNITION, DEMO: the new state */
    uint32_t held_ms; /* BUTTON_RELEASE: how long it was held */
} fp_io_event_t;

/* Called from io_task: must not block. */
typedef void (*fp_io_event_cb_t)(const fp_io_event_t *event, void *ctx);

/*
 * Initialise the LED and the inputs and start io_task. The switch positions
 * found at start are reported once as IGNITION / DEMO events. A button that
 * is already held at start is ignored until it has been released once.
 */
esp_err_t fp_io_start(fp_io_event_cb_t on_event, void *ctx);

/* Debounced switch states; safe from any task. */
bool fp_io_ignition(void);
bool fp_io_demo(void);

/* LED inputs; safe from any task. */
void fp_io_led_set_ble(fp_led_ble_t state);
void fp_io_led_set_calibrated(bool calibrated);
void fp_io_led_set_in_trip(bool in_trip);
void fp_io_led_flash(fp_led_flash_t flash);
