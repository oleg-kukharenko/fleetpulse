/*
 * fp_motion — motion_task (spec §6.1, §6.4, §6.5): IMU samples -> mounting
 * calibration (kept in NVS) -> event detector; window statistics for the
 * summaries and the motion level for the trip state machine.
 */
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "calib.h"
#include "detector.h"
#include "esp_err.h"
#include "fp_imu.h"

typedef struct {
    void (*on_event)(const det_event_t *event, void *ctx);      /* from motion_task */
    void (*on_calibration)(calib_result_t result, void *ctx);   /* from motion_task */
    void *ctx;
} fp_motion_callbacks_t;

typedef struct {
    float a_long_mean, a_long_min, a_long_max;
    float a_lat_mean, a_lat_min, a_lat_max;
    float a_peak;       /* max |a_lin| */
    float yaw_rate_dps; /* mean */
    uint32_t samples;
} fp_motion_window_t;

/* Load the calibration from NVS and start motion_task. */
esp_err_t fp_motion_start(const fp_motion_callbacks_t *callbacks);

/* The fp_imu sink: queues a sample for motion_task (never blocks). */
void fp_motion_imu_sink(const fp_imu_sample_t *sample, void *ctx);

/* Level calibration over the next calibration.level_window_ms (async). */
void fp_motion_calibrate_level(void);
/* "+X" / "-X" / "+Y" / "-Y": stored; re-applied when the level is known. */
calib_result_t fp_motion_set_forward_axis(const char *axis);
void fp_motion_reset_calibration(void);

bool fp_motion_calibrated(void);
void fp_motion_forward_axis(char out[4]);

/* Statistics since the previous call (the summary window); resets them. */
void fp_motion_take_window(fp_motion_window_t *out);
/* RMS of |a_lin| over motion.window_ms, g. */
float fp_motion_rms_g(void);
