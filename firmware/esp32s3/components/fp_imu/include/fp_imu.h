/*
 * fp_imu — ICM-20948 sampling (spec §6.3): imu_task reads accel + gyro + temp
 * at the configured rate, keeps the last ring_s seconds in PSRAM and hands
 * every sample to a sink. Pins, ranges and rates: config/device.yaml.
 */
#pragma once

#include <stddef.h>
#include <stdint.h>

#include "esp_err.h"

typedef struct {
    int64_t t_us;       /* esp_timer time of the read */
    float a_g[3];       /* acceleration, device frame, g */
    float w_dps[3];     /* angular rate, device frame, deg/s */
    float temp_c;
} fp_imu_sample_t;

/* Called from imu_task for every sample: must not block. */
typedef void (*fp_imu_sink_t)(const fp_imu_sample_t *sample, void *ctx);

/* Probe and configure the IMU, start imu_task. sink may be NULL. */
esp_err_t fp_imu_start(fp_imu_sink_t sink, void *ctx);

/* Copy up to max newest samples, oldest first; returns the number copied. */
size_t fp_imu_history(fp_imu_sample_t *out, size_t max);
