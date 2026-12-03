/*
 * fp_gps — u-blox NEO-M8N / M10 (NEO-6M compatible) over UART (spec §6.6):
 * autobaud, NMEA RMC + GGA, the latest fix for the rest of the firmware.
 * Port, pins, baud rates and timeouts: config/device.yaml.
 */
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "esp_err.h"

typedef struct {
    bool fix;               /* RMC valid and GGA quality > 0 */
    double lat_deg, lon_deg;
    float altitude_m, speed_mps, heading_deg, hdop;
    uint8_t satellites;
    bool has_utc;
    int64_t utc_ms;         /* epoch ms of the last RMC with date and time */
    int64_t updated_us;     /* esp_timer time of the last valid sentence */
} fp_gps_state_t;

/* Start gps_task. */
esp_err_t fp_gps_start(void);

/* Copy of the latest state; false while no valid sentence was received. */
bool fp_gps_get(fp_gps_state_t *out);
