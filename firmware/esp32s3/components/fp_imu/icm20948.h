/* ICM-20948 register-level access (TDK DS-000189). Internal to fp_imu. */
#pragma once

#include <stdint.h>

#include "driver/i2c_master.h"
#include "esp_err.h"

typedef struct {
    i2c_master_dev_handle_t dev;
    int bank;            /* cached REG_BANK_SEL, -1 = unknown */
    float accel_lsb_per_g;
    float gyro_lsb_per_dps;
} icm20948_t;

typedef struct {
    uint8_t accel_fs_sel, gyro_fs_sel;
    uint16_t accel_smplrt_div;
    uint8_t gyro_smplrt_div;
    uint8_t accel_dlpf_cfg, gyro_dlpf_cfg;
    uint32_t reset_delay_ms;
    uint32_t data_ready_timeout_ms;
} icm20948_config_t;

/* Datasheet full-scale selectors; ESP_ERR_INVALID_ARG for other ranges. */
esp_err_t icm20948_accel_fs_sel(int range_g, uint8_t *sel, float *lsb_per_g);
esp_err_t icm20948_gyro_fs_sel(int range_dps, uint8_t *sel, float *lsb_per_dps);

esp_err_t icm20948_who_am_i(icm20948_t *imu, uint8_t *id);
/* Reset, configure and wait until the first sample is ready: before that
 * the data registers read zero, which downstream would look like a jolt. */
esp_err_t icm20948_configure(icm20948_t *imu, const icm20948_config_t *cfg);
/* One burst ACCEL_XOUT_H..TEMP_OUT_L (14 bytes), converted to units. */
esp_err_t icm20948_read(icm20948_t *imu, float a_g[3], float w_dps[3], float *temp_c);
