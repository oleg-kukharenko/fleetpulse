/*
 * Host tests of calibration and the event detector (spec §6.4, §6.5, §8.12)
 * with the real thresholds of config/device.yaml (fp_config_gen.h).
 * Signals are physical: the accelerometer reads the specific force in the
 * device frame, a_dev = D^T * f_vehicle, D = device axes in vehicle frame.
 */
#include <math.h>
#include <stdlib.h>
#include <string.h>

#include "calib.h"
#include "detector.h"
#include "fp_config_gen.h"
#include "unity.h"

#define DT_MS (1000 / FP_CFG_DEVICE_IMU_SAMPLE_RATE_HZ)
#define DEG (3.14159265358979f / 180.0f)
#define MAX_EVENTS 64

static det_config_t config(void)
{
    return (det_config_t){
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
}

static const calib_level_cfg_t LEVEL = {FP_CFG_DEVICE_CALIBRATION_LEVEL_AXIS_STD_MAX_G,
                                        FP_CFG_DEVICE_CALIBRATION_LEVEL_GRAVITY_TOLERANCE_G};

/* ---- simulated world ---------------------------------------------------- */

typedef struct {
    float D[3][3]; /* rows: device x, y, z axes expressed in the vehicle frame */
    detector_t det;
    uint32_t t_ms;
    det_event_t events[MAX_EVENTS];
    int n_events;
} world_t;

static void cross(const float a[3], const float b[3], float out[3])
{
    out[0] = a[1] * b[2] - a[2] * b[1];
    out[1] = a[2] * b[0] - a[0] * b[2];
    out[2] = a[0] * b[1] - a[1] * b[0];
}

static void flat_mount(world_t *w)
{
    float D[3][3] = {{1, 0, 0}, {0, 1, 0}, {0, 0, 1}};
    memcpy(w->D, D, sizeof D);
}

static void reading(const world_t *w, const float f[3], float a_dev[3])
{
    for (int k = 0; k < 3; k++) {
        a_dev[k] = w->D[k][0] * f[0] + w->D[k][1] * f[1] + w->D[k][2] * f[2];
    }
}

/* Specific force of a vehicle tilted by pitch (nose down > 0) and roll. */
static void tilted(float pitch_deg, float roll_deg, float f[3])
{
    float p = pitch_deg * DEG, r = roll_deg * DEG;
    f[0] = -sinf(p);
    f[1] = sinf(r) * cosf(p);
    f[2] = cosf(r) * cosf(p);
}

static void run(world_t *w, const float f[3], uint32_t ms)
{
    float a[3];
    reading(w, f, a);
    for (uint32_t t = 0; t < ms; t += DT_MS) {
        w->n_events += det_update(&w->det, w->t_ms, a, &w->events[w->n_events], MAX_EVENTS - w->n_events);
        w->t_ms += DT_MS;
    }
}

static void rest(world_t *w, uint32_t ms)
{
    const float f[3] = {0, 0, 1};
    run(w, f, ms);
}

static void calibrate(world_t *w, const char *forward)
{
    enum { N = FP_CFG_DEVICE_CALIBRATION_LEVEL_WINDOW_MS / DT_MS };
    static float samples[N][3];
    const float f[3] = {0, 0, 1};
    for (int i = 0; i < N; i++) {
        reading(w, f, samples[i]);
        samples[i][i % 3] += (i % 2 ? 0.002f : -0.002f); /* sensor noise */
    }
    float up[3], fwd[3], R[3][3];
    TEST_ASSERT_EQUAL(CALIB_OK, calib_level((const float (*)[3])samples, N, &LEVEL, up));
    TEST_ASSERT_EQUAL(CALIB_OK, calib_forward_axis(forward, fwd));
    TEST_ASSERT_EQUAL(CALIB_OK, calib_rotation(up, fwd, R));
    det_set_rotation(&w->det, R);
}

static void start(world_t *w, bool calibrated)
{
    memset(w, 0, sizeof *w);
    flat_mount(w);
    det_config_t cfg = config();
    det_init(&w->det, &cfg);
    if (calibrated) {
        calibrate(w, FP_CFG_DEVICE_CALIBRATION_FORWARD_AXIS_DEFAULT);
    }
    rest(w, 1000);
}

static void assert_single(const world_t *w, det_type_t type, det_axis_t axis, det_severity_t severity)
{
    TEST_ASSERT_EQUAL_INT_MESSAGE(1, w->n_events, "number of events");
    TEST_ASSERT_EQUAL_INT(type, w->events[0].type);
    TEST_ASSERT_EQUAL_INT(axis, w->events[0].axis);
    TEST_ASSERT_EQUAL_INT(severity, w->events[0].severity);
}

void setUp(void) {}
void tearDown(void) {}

/* ---- calibration ------------------------------------------------------- */

static void test_calibration_rejects_motion_and_wrong_gravity(void)
{
    enum { N = 200 };
    static float s[N][3];
    float up[3];
    srand(1);
    for (int i = 0; i < N; i++) {
        s[i][0] = 0.1f * ((float)rand() / RAND_MAX - 0.5f); /* std ≈ 0.03 g */
        s[i][1] = 0;
        s[i][2] = 1;
    }
    TEST_ASSERT_EQUAL(CALIB_MOVING, calib_level((const float (*)[3])s, N, &LEVEL, up));
    for (int i = 0; i < N; i++) {
        s[i][0] = 0;
        s[i][2] = 1.1f;
    }
    TEST_ASSERT_EQUAL(CALIB_NOT_1G, calib_level((const float (*)[3])s, N, &LEVEL, up));
}

static void test_forward_axis_must_be_horizontal(void)
{
    const float up_x[3] = {1, 0, 0};
    float fwd[3], R[3][3];
    TEST_ASSERT_EQUAL(CALIB_OK, calib_forward_axis("+X", fwd));
    TEST_ASSERT_EQUAL(CALIB_BAD_FORWARD, calib_rotation(up_x, fwd, R));
    TEST_ASSERT_EQUAL(CALIB_BAD_FORWARD, calib_forward_axis("+Z", fwd));
}

/* ---- detector (spec §8.12) ----------------------------------------------- */

static void test_tilt_nose_down_25_is_braking(void)
{
    world_t w;
    start(&w, true);
    float f[3];
    tilted(25, 0, f);
    run(&w, f, 1000);
    rest(&w, 1000);
    assert_single(&w, DET_HARSH_BRAKING, DET_AXIS_LONG, DET_WARN);
    TEST_ASSERT_FLOAT_WITHIN(0.05f, sinf(25 * DEG), w.events[0].peak_g);
    TEST_ASSERT_GREATER_OR_EQUAL_UINT32(FP_CFG_DEVICE_DETECTOR_HARSH_BRAKING_MIN_DURATION_MS,
                                        w.events[0].duration_ms);
}

static void test_tilt_nose_up_is_accel(void)
{
    world_t w;
    start(&w, true);
    float f[3];
    tilted(-25, 0, f);
    run(&w, f, 1000);
    rest(&w, 1000);
    assert_single(&w, DET_HARSH_ACCEL, DET_AXIS_LONG, DET_WARN);
}

static void test_roll_35_is_cornering(void)
{
    world_t w;
    start(&w, true);
    float f[3];
    tilted(0, 35, f);
    run(&w, f, 1500);
    rest(&w, 1000);
    assert_single(&w, DET_HARSH_CORNERING, DET_AXIS_LAT, DET_WARN);
}

static void test_steep_tilt_is_critical(void)
{
    world_t w;
    start(&w, true);
    float f[3];
    tilted(45, 0, f); /* 0.71 g >= critical_ratio * 0.40 g */
    run(&w, f, 1000);
    rest(&w, 1000);
    assert_single(&w, DET_HARSH_BRAKING, DET_AXIS_LONG, DET_CRITICAL);
}

static void test_short_tilt_is_ignored(void)
{
    world_t w;
    start(&w, true);
    float f[3];
    tilted(30, 0, f);
    run(&w, f, FP_CFG_DEVICE_DETECTOR_HARSH_BRAKING_MIN_DURATION_MS / 2);
    rest(&w, 1000);
    TEST_ASSERT_EQUAL_INT(0, w.n_events);
}

static void test_sine_2hz_03g_gives_nothing(void)
{
    world_t w;
    start(&w, true);
    for (uint32_t t = 0; t < 10000; t += DT_MS) {
        float f[3] = {0.3f * sinf(2 * 3.14159265f * 2.0f * t / 1000.0f), 0, 1};
        run(&w, f, DT_MS);
    }
    TEST_ASSERT_EQUAL_INT(0, w.n_events);
}

static void spike(world_t *w, float g)
{
    const float f[3] = {g, 0, 1};
    run(w, f, DT_MS);
}

static void test_impact_spike(void)
{
    world_t w;
    start(&w, true);
    spike(&w, 3.0f);
    rest(&w, 500);
    assert_single(&w, DET_IMPACT, DET_AXIS_MAG, DET_CRITICAL);
    TEST_ASSERT_FLOAT_WITHIN(0.01f, 3.0f, w.events[0].peak_g);
}

static void test_impact_refractory(void)
{
    world_t w;
    start(&w, true);
    spike(&w, 3.0f);
    rest(&w, FP_CFG_DEVICE_DETECTOR_REFRACTORY_MS / 2);
    spike(&w, 3.0f); /* within the refractory period: suppressed */
    TEST_ASSERT_EQUAL_INT(1, w.n_events);
    rest(&w, FP_CFG_DEVICE_DETECTOR_REFRACTORY_MS);
    spike(&w, 3.0f);
    TEST_ASSERT_EQUAL_INT(2, w.n_events);
}

static void test_uncalibrated_only_impact(void)
{
    world_t w;
    start(&w, false);
    float f[3];
    tilted(30, 0, f);
    run(&w, f, 1500);
    rest(&w, 1000);
    TEST_ASSERT_EQUAL_INT_MESSAGE(0, w.n_events, "no harsh events without calibration");
    spike(&w, 3.0f);
    assert_single(&w, DET_IMPACT, DET_AXIS_MAG, DET_CRITICAL);
}

static void test_dominant_axis(void)
{
    world_t w;
    start(&w, true);
    float f[3];
    tilted(26, 45, f); /* lateral ≈ 0.64 g (1.27x) dominates longitudinal ≈ 0.44 g (1.1x) */
    run(&w, f, 1500);
    rest(&w, 1000);
    assert_single(&w, DET_HARSH_CORNERING, DET_AXIS_LAT, DET_WARN);
}

/* A board mounted turned and tilted: device +Y points forward, 20° nose up. */
static void test_rotated_mount_after_calibration(void)
{
    world_t w;
    memset(&w, 0, sizeof w);
    const float t = 20 * DEG;
    const float dy[3] = {cosf(t), 0, sinf(t)}; /* device y: forward, tilted up */
    const float dz[3] = {-sinf(t), 0, cosf(t)};
    float dx[3];
    cross(dy, dz, dx);
    memcpy(w.D[0], dx, sizeof dx);
    memcpy(w.D[1], dy, sizeof dy);
    memcpy(w.D[2], dz, sizeof dz);
    det_config_t cfg = config();
    det_init(&w.det, &cfg);
    calibrate(&w, "+Y");
    rest(&w, 1000);
    const float braking[3] = {-0.45f, 0, 1}; /* 0.45 g deceleration */
    run(&w, braking, 1000);
    rest(&w, 1000);
    assert_single(&w, DET_HARSH_BRAKING, DET_AXIS_LONG, DET_WARN);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_calibration_rejects_motion_and_wrong_gravity);
    RUN_TEST(test_forward_axis_must_be_horizontal);
    RUN_TEST(test_tilt_nose_down_25_is_braking);
    RUN_TEST(test_tilt_nose_up_is_accel);
    RUN_TEST(test_roll_35_is_cornering);
    RUN_TEST(test_steep_tilt_is_critical);
    RUN_TEST(test_short_tilt_is_ignored);
    RUN_TEST(test_sine_2hz_03g_gives_nothing);
    RUN_TEST(test_impact_spike);
    RUN_TEST(test_impact_refractory);
    RUN_TEST(test_uncalibrated_only_impact);
    RUN_TEST(test_dominant_axis);
    RUN_TEST(test_rotated_mount_after_calibration);
    return UNITY_END();
}
