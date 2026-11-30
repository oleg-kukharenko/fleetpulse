/*
 * fp_io — local I/O of the module: status LED (and, next, DIP switches,
 * calibration button, battery ADC). Pins and timings: config/device.yaml.
 */
#pragma once

#include "esp_err.h"

typedef enum {
    FP_LED_OFF = 0,
    FP_LED_ADVERTISING, /* blue, blinking */
    FP_LED_CONNECTED,   /* blue, steady */
} fp_led_mode_t;

/* Initialise the LED and start io_task. Call once. */
esp_err_t fp_io_start(void);

/* Select the LED pattern; safe from any task. */
void fp_io_led_set_mode(fp_led_mode_t mode);
