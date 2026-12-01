#include "fp_motion.h"

#include <float.h>
#include <math.h>
#include <string.h>

#include "esp_check.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"
#include "freertos/task.h"
#include "nvs.h"

#include "fp_config_gen.h"

static const char *TAG = "fp_motion";

#define NVS_NAMESPACE "fp_motion"
#define NVS_KEY_UP "up"
#define NVS_KEY_FWD "fwd"
#define CAL_SAMPLES (FP_CFG_DEVICE_CALIBRATION_LEVEL_WINDOW_MS * FP_CFG_DEVICE_IMU_SAMPLE_RATE_HZ / 1000)
#define RMS_SAMPLES (FP_CFG_DEVICE_MOTION_WINDOW_MS * FP_CFG_DEVICE_IMU_SAMPLE_RATE_HZ / 1000)
#define EVENTS_PER_SAMPLE 4

static QueueHandle_t s_queue;
static fp_motion_callbacks_t s_cb;
static detector_t s_det;
static uint32_t s_dropped;

/* Calibration: level ("up") and forward axis; R when both are known. */
static portMUX_TYPE s_lock = portMUX_INITIALIZER_UNLOCKED;
static bool s_have_up;
static float s_up[3];
static char s_fwd[4] = FP_CFG_DEVICE_CALIBRATION_FORWARD_AXIS_DEFAULT;
static volatile bool s_calibrated;
static volatile bool s_cal_request, s_reset_request, s_fwd_changed;
static float s_cal_buf[CAL_SAMPLES][3];
static int s_cal_n = -1; /* -1: not collecting */

/* Summary window (guarded by s_lock). */
static fp_motion_window_t s_win;
static double s_sum_long, s_sum_lat, s_sum_yaw;

/* Motion level: ring of |a_lin|^2. */
static float s_rms_ring[RMS_SAMPLES];
static int s_rms_head, s_rms_count;
static double s_rms_sum;
static volatile float s_rms;

static void window_reset(void)
{
    s_win = (fp_motion_window_t){.a_long_min = FLT_MAX, .a_long_max = -FLT_MAX, .a_lat_min = FLT_MAX,
                                 .a_lat_max = -FLT_MAX};
    s_sum_long = s_sum_lat = s_sum_yaw = 0;
}

static esp_err_t nvs_save(void)
{
    nvs_handle_t h;
    ESP_RETURN_ON_ERROR(nvs_open(NVS_NAMESPACE, NVS_READWRITE, &h), TAG, "nvs open");
    esp_err_t err = s_have_up ? nvs_set_blob(h, NVS_KEY_UP, s_up, sizeof s_up) : nvs_erase_key(h, NVS_KEY_UP);
    if (err == ESP_ERR_NVS_NOT_FOUND) {
        err = ESP_OK;
    }
    if (err == ESP_OK) {
        err = nvs_set_str(h, NVS_KEY_FWD, s_fwd);
    }
    if (err == ESP_OK) {
        err = nvs_commit(h);
    }
    nvs_close(h);
    return err;
}

static void nvs_load(void)
{
    nvs_handle_t h;
    if (nvs_open(NVS_NAMESPACE, NVS_READONLY, &h) != ESP_OK) {
        return; /* nothing stored yet */
    }
    size_t len = sizeof s_up;
    s_have_up = nvs_get_blob(h, NVS_KEY_UP, s_up, &len) == ESP_OK && len == sizeof s_up;
    char fwd[sizeof s_fwd];
    len = sizeof fwd;
    float probe[3];
    if (nvs_get_str(h, NVS_KEY_FWD, fwd, &len) == ESP_OK && calib_forward_axis(fwd, probe) == CALIB_OK) {
        memcpy(s_fwd, fwd, sizeof s_fwd);
    }
    nvs_close(h);
}

/* Recompute R from up + forward; returns the result. */
static calib_result_t apply_calibration(void)
{
    float fwd[3], R[3][3];
    calib_result_t r = calib_forward_axis(s_fwd, fwd);
    if (r == CALIB_OK) {
        r = calib_rotation(s_up, fwd, R);
    }
    if (r == CALIB_OK) {
        det_set_rotation(&s_det, R);
        s_calibrated = true;
    }
    return r;
}

static void finish_level(void)
{
    const calib_level_cfg_t cfg = {FP_CFG_DEVICE_CALIBRATION_LEVEL_AXIS_STD_MAX_G,
                                   FP_CFG_DEVICE_CALIBRATION_LEVEL_GRAVITY_TOLERANCE_G};
    float up[3];
    calib_result_t r = calib_level((const float (*)[3])s_cal_buf, CAL_SAMPLES, &cfg, up);
    if (r == CALIB_OK) {
        float prev[3];
        bool had = s_have_up;
        memcpy(prev, s_up, sizeof prev);
        memcpy(s_up, up, sizeof up);
        s_have_up = true;
        r = apply_calibration();
        if (r == CALIB_OK) {
            esp_err_t err = nvs_save();
            if (err != ESP_OK) {
                ESP_LOGE(TAG, "calibration not saved: %s", esp_err_to_name(err));
            }
        } else { /* keep the previous level */
            memcpy(s_up, prev, sizeof prev);
            s_have_up = had;
        }
    }
    ESP_LOGI(TAG, "level calibration: %d (up %.3f %.3f %.3f, forward %s)", r, up[0], up[1], up[2], s_fwd);
    if (s_cb.on_calibration) {
        s_cb.on_calibration(r, s_cb.ctx);
    }
}

static void process(const fp_imu_sample_t *s)
{
    if (s_reset_request) {
        s_reset_request = false;
        s_have_up = false;
        s_calibrated = false;
        det_clear_rotation(&s_det);
        esp_err_t err = nvs_save();
        ESP_LOGI(TAG, "calibration reset%s", err == ESP_OK ? "" : " (NVS failed)");
    }
    if (s_fwd_changed) {
        s_fwd_changed = false;
        if (s_have_up && apply_calibration() != CALIB_OK) {
            ESP_LOGW(TAG, "forward axis %s is vertical for this mounting", s_fwd);
        }
        nvs_save();
    }
    if (s_cal_request) {
        s_cal_request = false;
        s_cal_n = 0;
    }
    if (s_cal_n >= 0) {
        memcpy(s_cal_buf[s_cal_n++], s->a_g, sizeof s->a_g);
        if (s_cal_n == CAL_SAMPLES) {
            s_cal_n = -1;
            finish_level();
        }
    }

    det_event_t ev[EVENTS_PER_SAMPLE];
    int n = det_update(&s_det, (uint32_t)(s->t_us / 1000), s->a_g, ev, EVENTS_PER_SAMPLE);

    float yaw = s->w_dps[2];
    if (s_calibrated) {
        yaw = s_det.R[2][0] * s->w_dps[0] + s_det.R[2][1] * s->w_dps[1] + s_det.R[2][2] * s->w_dps[2];
    }
    portENTER_CRITICAL(&s_lock);
    s_win.samples++;
    s_sum_long += s_det.a_long;
    s_sum_lat += s_det.a_lat;
    s_sum_yaw += yaw;
    s_win.a_long_min = fminf(s_win.a_long_min, s_det.a_long);
    s_win.a_long_max = fmaxf(s_win.a_long_max, s_det.a_long);
    s_win.a_lat_min = fminf(s_win.a_lat_min, s_det.a_lat);
    s_win.a_lat_max = fmaxf(s_win.a_lat_max, s_det.a_lat);
    s_win.a_peak = fmaxf(s_win.a_peak, s_det.a_lin_norm);
    portEXIT_CRITICAL(&s_lock);

    float sq = s_det.a_lin_norm * s_det.a_lin_norm;
    if (s_rms_count == RMS_SAMPLES) {
        s_rms_sum -= s_rms_ring[s_rms_head];
    } else {
        s_rms_count++;
    }
    s_rms_ring[s_rms_head] = sq;
    s_rms_head = (s_rms_head + 1) % RMS_SAMPLES;
    s_rms_sum += sq;
    s_rms = (float)sqrt(fmax(s_rms_sum, 0) / s_rms_count);

    for (int i = 0; i < n; i++) {
        if (s_cb.on_event) {
            s_cb.on_event(&ev[i], s_cb.ctx);
        }
    }
}

static void motion_task(void *arg)
{
    (void)arg;
    fp_imu_sample_t s;
    for (;;) {
        if (xQueueReceive(s_queue, &s, portMAX_DELAY) == pdTRUE) {
            process(&s);
        }
    }
}

void fp_motion_imu_sink(const fp_imu_sample_t *sample, void *ctx)
{
    (void)ctx;
    if (xQueueSend(s_queue, sample, 0) != pdTRUE) {
        s_dropped++;
    }
}

esp_err_t fp_motion_start(const fp_motion_callbacks_t *callbacks)
{
    s_cb = *callbacks;
    const det_config_t cfg = {
        .sample_rate_hz = FP_CFG_DEVICE_IMU_SAMPLE_RATE_HZ,
        .lpf_cutoff_hz = FP_CFG_DEVICE_FILTER_LPF_CUTOFF_HZ,
        .gravity_tracker_hz = FP_CFG_DEVICE_FILTER_GRAVITY_TRACKER_HZ,
        .braking = {FP_CFG_DEVICE_DETECTOR_HARSH_BRAKING_ENTER_G, FP_CFG_DEVICE_DETECTOR_HARSH_BRAKING_EXIT_G,
                    FP_CFG_DEVICE_DETECTOR_HARSH_BRAKING_MIN_DURATION_MS},
        .accel = {FP_CFG_DEVICE_DETECTOR_HARSH_ACCEL_ENTER_G, FP_CFG_DEVICE_DETECTOR_HARSH_ACCEL_EXIT_G,
                  FP_CFG_DEVICE_DETECTOR_HARSH_ACCEL_MIN_DURATION_MS},
        .cornering = {FP_CFG_DEVICE_DETECTOR_HARSH_CORNERING_ENTER_G, FP_CFG_DEVICE_DETECTOR_HARSH_CORNERING_EXIT_G,
                      FP_CFG_DEVICE_DETECTOR_HARSH_CORNERING_MIN_DURATION_MS},
        .impact_g = FP_CFG_DEVICE_DETECTOR_IMPACT_G,
        .refractory_ms = FP_CFG_DEVICE_DETECTOR_REFRACTORY_MS,
        .critical_ratio = FP_CFG_DEVICE_DETECTOR_CRITICAL_RATIO,
    };
    det_init(&s_det, &cfg);
    window_reset();
    nvs_load();
    if (s_have_up && apply_calibration() != CALIB_OK) {
        ESP_LOGW(TAG, "stored calibration unusable: not calibrated");
    }
    ESP_LOGI(TAG, "calibrated: %s, forward %s", s_calibrated ? "yes" : "no", s_fwd);

    s_queue = xQueueCreate(FP_CFG_DEVICE_TASKS_MOTION_QUEUE_LEN, sizeof(fp_imu_sample_t));
    ESP_RETURN_ON_FALSE(s_queue, ESP_ERR_NO_MEM, TAG, "queue");
    BaseType_t ok = xTaskCreatePinnedToCore(motion_task, "motion", FP_CFG_DEVICE_TASKS_MOTION_STACK_BYTES, NULL,
                                            FP_CFG_DEVICE_TASKS_MOTION_PRIORITY, NULL,
                                            FP_CFG_DEVICE_TASKS_MOTION_CORE);
    ESP_RETURN_ON_FALSE(ok == pdPASS, ESP_ERR_NO_MEM, TAG, "motion_task");
    return ESP_OK;
}

void fp_motion_calibrate_level(void)
{
    s_cal_request = true;
}

calib_result_t fp_motion_set_forward_axis(const char *axis)
{
    float probe[3];
    if (calib_forward_axis(axis, probe) != CALIB_OK) {
        return CALIB_BAD_FORWARD;
    }
    if (s_have_up) {
        float R[3][3];
        if (calib_rotation(s_up, probe, R) != CALIB_OK) {
            return CALIB_BAD_FORWARD;
        }
    }
    portENTER_CRITICAL(&s_lock);
    strncpy(s_fwd, axis, sizeof s_fwd - 1);
    portEXIT_CRITICAL(&s_lock);
    s_fwd_changed = true;
    return CALIB_OK;
}

void fp_motion_reset_calibration(void)
{
    s_reset_request = true;
}

bool fp_motion_calibrated(void)
{
    return s_calibrated;
}

void fp_motion_forward_axis(char out[4])
{
    portENTER_CRITICAL(&s_lock);
    memcpy(out, s_fwd, 4);
    portEXIT_CRITICAL(&s_lock);
}

void fp_motion_take_window(fp_motion_window_t *out)
{
    portENTER_CRITICAL(&s_lock);
    *out = s_win;
    if (s_win.samples > 0) {
        out->a_long_mean = (float)(s_sum_long / s_win.samples);
        out->a_lat_mean = (float)(s_sum_lat / s_win.samples);
        out->yaw_rate_dps = (float)(s_sum_yaw / s_win.samples);
    } else {
        out->a_long_min = out->a_long_max = out->a_lat_min = out->a_lat_max = 0;
    }
    window_reset();
    portEXIT_CRITICAL(&s_lock);
}

float fp_motion_rms_g(void)
{
    return s_rms;
}
