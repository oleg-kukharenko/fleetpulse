#include "fp_imu.h"

#include <inttypes.h>
#include <math.h>
#include <string.h>

#include "driver/i2c_master.h"
#include "esp_check.h"
#include "esp_heap_caps.h"
#include "esp_log.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "freertos/task.h"

#include "fp_config_gen.h"
#include "icm20948.h"

static const char *TAG = "fp_imu";

static const uint8_t ADDRESSES[] = FP_CFG_DEVICE_IMU_ADDRESSES;
#define PERIOD_US (1000000 / FP_CFG_DEVICE_IMU_SAMPLE_RATE_HZ)
#define RING_LEN (FP_CFG_DEVICE_IMU_SAMPLE_RATE_HZ * FP_CFG_DEVICE_IMU_RING_S)

static i2c_master_bus_handle_t s_bus;
static icm20948_t s_imu;
static icm20948_config_t s_cfg;
static uint8_t s_addr;
static TaskHandle_t s_task;
static esp_timer_handle_t s_tick;
static fp_imu_sink_t s_sink;
static void *s_sink_ctx;

/* PSRAM ring of the last ring_s seconds. */
static fp_imu_sample_t *s_ring;
static size_t s_ring_head, s_ring_count;
static SemaphoreHandle_t s_ring_lock;

static void ring_put(const fp_imu_sample_t *s)
{
    xSemaphoreTake(s_ring_lock, portMAX_DELAY);
    s_ring[s_ring_head] = *s;
    s_ring_head = (s_ring_head + 1) % RING_LEN;
    if (s_ring_count < RING_LEN) {
        s_ring_count++;
    }
    xSemaphoreGive(s_ring_lock);
}

size_t fp_imu_history(fp_imu_sample_t *out, size_t max)
{
    if (s_ring == NULL) {
        return 0;
    }
    xSemaphoreTake(s_ring_lock, portMAX_DELAY);
    size_t n = max < s_ring_count ? max : s_ring_count;
    size_t start = (s_ring_head + RING_LEN - n) % RING_LEN;
    for (size_t i = 0; i < n; i++) {
        out[i] = s_ring[(start + i) % RING_LEN];
    }
    xSemaphoreGive(s_ring_lock);
    return n;
}

/* Find the IMU at one of the configured addresses and check WHO_AM_I. */
static esp_err_t attach(void)
{
    for (size_t i = 0; i < sizeof ADDRESSES; i++) {
        if (i2c_master_probe(s_bus, ADDRESSES[i], FP_CFG_DEVICE_I2C_TIMEOUT_MS) != ESP_OK) {
            continue;
        }
        i2c_device_config_t dev = {
            .dev_addr_length = I2C_ADDR_BIT_LEN_7,
            .device_address = ADDRESSES[i],
            .scl_speed_hz = FP_CFG_DEVICE_I2C_CLOCK_HZ,
        };
        ESP_RETURN_ON_ERROR(i2c_master_bus_add_device(s_bus, &dev, &s_imu.dev), TAG, "add device");
        s_imu.bank = -1;
        uint8_t id = 0;
        esp_err_t err = icm20948_who_am_i(&s_imu, &id);
        if (err == ESP_OK && id == FP_CFG_DEVICE_IMU_WHO_AM_I) {
            s_addr = ADDRESSES[i];
            ESP_LOGI(TAG, "ICM-20948 at 0x%02x, WHO_AM_I 0x%02x", s_addr, id);
            return ESP_OK;
        }
        ESP_LOGW(TAG, "0x%02x answers, WHO_AM_I 0x%02x (want 0x%02x)", ADDRESSES[i], id, FP_CFG_DEVICE_IMU_WHO_AM_I);
        i2c_master_bus_rm_device(s_imu.dev);
        s_imu.dev = NULL;
    }
    ESP_LOGE(TAG, "no ICM-20948 on SDA %d / SCL %d", FP_CFG_DEVICE_GPIO_I2C_SDA, FP_CFG_DEVICE_GPIO_I2C_SCL);
    return ESP_ERR_NOT_FOUND;
}

static esp_err_t reinit_bus(void)
{
    ESP_RETURN_ON_ERROR(i2c_master_bus_reset(s_bus), TAG, "bus reset");
    return icm20948_configure(&s_imu, &s_cfg);
}

static void IRAM_ATTR on_tick(void *arg)
{
    (void)arg;
    xTaskNotifyGive(s_task);
}

static void imu_task(void *arg)
{
    (void)arg;
    int64_t window_start = esp_timer_get_time();
    uint32_t samples = 0, errors = 0, streak = 0;
    double sum_norm = 0;

    for (;;) {
        ulTaskNotifyTake(pdTRUE, portMAX_DELAY);
        fp_imu_sample_t s = {.t_us = esp_timer_get_time()};
        if (icm20948_read(&s_imu, s.a_g, s.w_dps, &s.temp_c) == ESP_OK) {
            streak = 0;
            samples++;
            sum_norm += sqrtf(s.a_g[0] * s.a_g[0] + s.a_g[1] * s.a_g[1] + s.a_g[2] * s.a_g[2]);
            ring_put(&s);
            if (s_sink) {
                s_sink(&s, s_sink_ctx);
            }
        } else {
            errors++;
            if (++streak >= FP_CFG_DEVICE_IMU_ERROR_REINIT_COUNT) {
                ESP_LOGW(TAG, "%" PRIu32 " I2C errors in a row: re-initialising the bus", streak);
                streak = 0;
                if (reinit_bus() != ESP_OK) {
                    ESP_LOGE(TAG, "re-initialisation failed");
                }
            }
        }

        int64_t elapsed = s.t_us - window_start;
        if (elapsed >= (int64_t)FP_CFG_DEVICE_IMU_RATE_LOG_PERIOD_MS * 1000) {
            ESP_LOGI(TAG, "rate %.1f Hz, |a| mean %.3f g, errors %" PRIu32, samples * 1e6 / (double)elapsed,
                     samples ? sum_norm / samples : 0.0, errors);
            window_start = s.t_us;
            samples = errors = 0;
            sum_norm = 0;
        }
    }
}

esp_err_t fp_imu_start(fp_imu_sink_t sink, void *ctx)
{
    s_sink = sink;
    s_sink_ctx = ctx;

    ESP_RETURN_ON_ERROR(icm20948_accel_fs_sel(FP_CFG_DEVICE_IMU_ACCEL_RANGE_G, &s_cfg.accel_fs_sel,
                                              &s_imu.accel_lsb_per_g),
                        TAG, "accel range %d g", FP_CFG_DEVICE_IMU_ACCEL_RANGE_G);
    ESP_RETURN_ON_ERROR(icm20948_gyro_fs_sel(FP_CFG_DEVICE_IMU_GYRO_RANGE_DPS, &s_cfg.gyro_fs_sel,
                                             &s_imu.gyro_lsb_per_dps),
                        TAG, "gyro range %d dps", FP_CFG_DEVICE_IMU_GYRO_RANGE_DPS);
    s_cfg.accel_smplrt_div = FP_CFG_DEVICE_IMU_ACCEL_SMPLRT_DIV;
    s_cfg.gyro_smplrt_div = FP_CFG_DEVICE_IMU_GYRO_SMPLRT_DIV;
    s_cfg.accel_dlpf_cfg = FP_CFG_DEVICE_IMU_ACCEL_DLPF_CFG;
    s_cfg.gyro_dlpf_cfg = FP_CFG_DEVICE_IMU_GYRO_DLPF_CFG;
    s_cfg.reset_delay_ms = FP_CFG_DEVICE_IMU_RESET_DELAY_MS;
    s_cfg.data_ready_timeout_ms = FP_CFG_DEVICE_IMU_DATA_READY_TIMEOUT_MS;

    s_ring = heap_caps_calloc(RING_LEN, sizeof *s_ring, MALLOC_CAP_SPIRAM);
    ESP_RETURN_ON_FALSE(s_ring, ESP_ERR_NO_MEM, TAG, "PSRAM ring of %d samples", RING_LEN);
    s_ring_lock = xSemaphoreCreateMutex();
    ESP_RETURN_ON_FALSE(s_ring_lock, ESP_ERR_NO_MEM, TAG, "ring lock");

    i2c_master_bus_config_t bus = {
        .i2c_port = FP_CFG_DEVICE_I2C_PORT,
        .sda_io_num = FP_CFG_DEVICE_GPIO_I2C_SDA,
        .scl_io_num = FP_CFG_DEVICE_GPIO_I2C_SCL,
        .clk_source = I2C_CLK_SRC_DEFAULT,
        .glitch_ignore_cnt = 7,
        .flags.enable_internal_pullup = true, /* in addition to the breakout's 10k */
    };
    ESP_RETURN_ON_ERROR(i2c_new_master_bus(&bus, &s_bus), TAG, "I2C bus");
    ESP_RETURN_ON_ERROR(attach(), TAG, "IMU not found");
    ESP_RETURN_ON_ERROR(icm20948_configure(&s_imu, &s_cfg), TAG, "configure");

    BaseType_t ok = xTaskCreatePinnedToCore(imu_task, "imu", FP_CFG_DEVICE_TASKS_IMU_STACK_BYTES, NULL,
                                            FP_CFG_DEVICE_TASKS_IMU_PRIORITY, &s_task, FP_CFG_DEVICE_TASKS_IMU_CORE);
    ESP_RETURN_ON_FALSE(ok == pdPASS, ESP_ERR_NO_MEM, TAG, "imu_task");

    const esp_timer_create_args_t tick = {.callback = on_tick, .name = "imu_tick", .dispatch_method = ESP_TIMER_TASK};
    ESP_RETURN_ON_ERROR(esp_timer_create(&tick, &s_tick), TAG, "timer");
    ESP_RETURN_ON_ERROR(esp_timer_start_periodic(s_tick, PERIOD_US), TAG, "timer start");
    ESP_LOGI(TAG, "sampling at %d Hz, accel ±%d g, gyro ±%d dps, ring %d s in PSRAM",
             FP_CFG_DEVICE_IMU_SAMPLE_RATE_HZ, FP_CFG_DEVICE_IMU_ACCEL_RANGE_G, FP_CFG_DEVICE_IMU_GYRO_RANGE_DPS,
             FP_CFG_DEVICE_IMU_RING_S);
    return ESP_OK;
}
