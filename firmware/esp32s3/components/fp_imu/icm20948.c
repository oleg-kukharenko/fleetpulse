#include "icm20948.h"

#include <inttypes.h>

#include "esp_check.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

#include "fp_config_gen.h"

static const char *TAG = "icm20948";

/* Register map (bank, address) — DS-000189 §7. */
#define REG_BANK_SEL 0x7F
/* bank 0 */
#define B0_WHO_AM_I 0x00
#define B0_PWR_MGMT_1 0x06
#define B0_PWR_MGMT_2 0x07
#define B0_INT_STATUS_1 0x1A /* bit 0: RAW_DATA_0_RDY_INT */
#define B0_ACCEL_XOUT_H 0x2D /* ..TEMP_OUT_L 0x3A: 14 bytes */
/* bank 2 */
#define B2_GYRO_SMPLRT_DIV 0x00
#define B2_GYRO_CONFIG_1 0x01
#define B2_ODR_ALIGN_EN 0x09
#define B2_ACCEL_SMPLRT_DIV_1 0x10
#define B2_ACCEL_SMPLRT_DIV_2 0x11
#define B2_ACCEL_CONFIG 0x14

#define PWR1_DEVICE_RESET 0x80
#define PWR1_CLKSEL_AUTO 0x01
#define PWR2_ALL_ON 0x00
#define CONFIG_FCHOICE_DLPF 0x01
#define BURST_LEN 14
#define TEMP_LSB_PER_C 333.87f
#define TEMP_OFFSET_C 21.0f

static esp_err_t select_bank(icm20948_t *imu, int bank)
{
    if (imu->bank == bank) {
        return ESP_OK;
    }
    uint8_t buf[2] = {REG_BANK_SEL, (uint8_t)(bank << 4)};
    esp_err_t err = i2c_master_transmit(imu->dev, buf, sizeof buf, FP_CFG_DEVICE_I2C_TIMEOUT_MS);
    imu->bank = err == ESP_OK ? bank : -1;
    return err;
}

static esp_err_t write_reg(icm20948_t *imu, int bank, uint8_t reg, uint8_t value)
{
    ESP_RETURN_ON_ERROR(select_bank(imu, bank), TAG, "bank %d", bank);
    uint8_t buf[2] = {reg, value};
    return i2c_master_transmit(imu->dev, buf, sizeof buf, FP_CFG_DEVICE_I2C_TIMEOUT_MS);
}

static esp_err_t read_regs(icm20948_t *imu, int bank, uint8_t reg, uint8_t *out, size_t len)
{
    ESP_RETURN_ON_ERROR(select_bank(imu, bank), TAG, "bank %d", bank);
    return i2c_master_transmit_receive(imu->dev, &reg, 1, out, len, FP_CFG_DEVICE_I2C_TIMEOUT_MS);
}

esp_err_t icm20948_accel_fs_sel(int range_g, uint8_t *sel, float *lsb_per_g)
{
    switch (range_g) {
    case 2: *sel = 0; *lsb_per_g = 16384.0f; return ESP_OK;
    case 4: *sel = 1; *lsb_per_g = 8192.0f; return ESP_OK;
    case 8: *sel = 2; *lsb_per_g = 4096.0f; return ESP_OK;
    case 16: *sel = 3; *lsb_per_g = 2048.0f; return ESP_OK;
    default: return ESP_ERR_INVALID_ARG;
    }
}

esp_err_t icm20948_gyro_fs_sel(int range_dps, uint8_t *sel, float *lsb_per_dps)
{
    switch (range_dps) {
    case 250: *sel = 0; *lsb_per_dps = 131.0f; return ESP_OK;
    case 500: *sel = 1; *lsb_per_dps = 65.5f; return ESP_OK;
    case 1000: *sel = 2; *lsb_per_dps = 32.8f; return ESP_OK;
    case 2000: *sel = 3; *lsb_per_dps = 16.4f; return ESP_OK;
    default: return ESP_ERR_INVALID_ARG;
    }
}

esp_err_t icm20948_who_am_i(icm20948_t *imu, uint8_t *id)
{
    return read_regs(imu, 0, B0_WHO_AM_I, id, 1);
}

esp_err_t icm20948_configure(icm20948_t *imu, const icm20948_config_t *cfg)
{
    imu->bank = -1;
    ESP_RETURN_ON_ERROR(write_reg(imu, 0, B0_PWR_MGMT_1, PWR1_DEVICE_RESET), TAG, "reset");
    vTaskDelay(pdMS_TO_TICKS(cfg->reset_delay_ms));
    imu->bank = -1; /* the reset returns REG_BANK_SEL to bank 0 */
    ESP_RETURN_ON_ERROR(write_reg(imu, 0, B0_PWR_MGMT_1, PWR1_CLKSEL_AUTO), TAG, "wake");
    ESP_RETURN_ON_ERROR(write_reg(imu, 0, B0_PWR_MGMT_2, PWR2_ALL_ON), TAG, "sensors on");

    ESP_RETURN_ON_ERROR(write_reg(imu, 2, B2_ODR_ALIGN_EN, 0x01), TAG, "ODR align");
    ESP_RETURN_ON_ERROR(write_reg(imu, 2, B2_GYRO_SMPLRT_DIV, cfg->gyro_smplrt_div), TAG, "gyro ODR");
    ESP_RETURN_ON_ERROR(write_reg(imu, 2, B2_GYRO_CONFIG_1,
                                  (uint8_t)(cfg->gyro_dlpf_cfg << 3 | cfg->gyro_fs_sel << 1 | CONFIG_FCHOICE_DLPF)),
                        TAG, "gyro config");
    ESP_RETURN_ON_ERROR(write_reg(imu, 2, B2_ACCEL_SMPLRT_DIV_1, (uint8_t)(cfg->accel_smplrt_div >> 8)), TAG,
                        "accel ODR");
    ESP_RETURN_ON_ERROR(write_reg(imu, 2, B2_ACCEL_SMPLRT_DIV_2, (uint8_t)(cfg->accel_smplrt_div & 0xFF)), TAG,
                        "accel ODR");
    ESP_RETURN_ON_ERROR(write_reg(imu, 2, B2_ACCEL_CONFIG,
                                  (uint8_t)(cfg->accel_dlpf_cfg << 3 | cfg->accel_fs_sel << 1 | CONFIG_FCHOICE_DLPF)),
                        TAG, "accel config");
    ESP_RETURN_ON_ERROR(select_bank(imu, 0), TAG, "bank 0"); /* reads happen in bank 0 */

    for (uint32_t waited = 0;; waited++) {
        uint8_t status = 0;
        ESP_RETURN_ON_ERROR(read_regs(imu, 0, B0_INT_STATUS_1, &status, 1), TAG, "status");
        if (status & 0x01) {
            return ESP_OK;
        }
        if (waited >= cfg->data_ready_timeout_ms) {
            ESP_LOGE(TAG, "no data ready within %" PRIu32 " ms", cfg->data_ready_timeout_ms);
            return ESP_ERR_TIMEOUT;
        }
        vTaskDelay(pdMS_TO_TICKS(1));
    }
}

static inline int16_t be16(const uint8_t *p)
{
    return (int16_t)((uint16_t)p[0] << 8 | p[1]);
}

esp_err_t icm20948_read(icm20948_t *imu, float a_g[3], float w_dps[3], float *temp_c)
{
    uint8_t raw[BURST_LEN];
    ESP_RETURN_ON_ERROR(read_regs(imu, 0, B0_ACCEL_XOUT_H, raw, sizeof raw), TAG, "burst");
    for (int i = 0; i < 3; i++) {
        a_g[i] = be16(&raw[2 * i]) / imu->accel_lsb_per_g;
        w_dps[i] = be16(&raw[6 + 2 * i]) / imu->gyro_lsb_per_dps;
    }
    *temp_c = be16(&raw[12]) / TEMP_LSB_PER_C + TEMP_OFFSET_C;
    return ESP_OK;
}
