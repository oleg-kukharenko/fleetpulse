/* Host tests of the trip state machine (spec §6.8) with config/device.yaml. */
#include "fp_config_gen.h"
#include "trip_fsm.h"
#include "unity.h"

#define TICK_MS 100

static const trip_config_t CFG = {
    FP_CFG_DEVICE_TRIP_STOP_TIMEOUT_MS, FP_CFG_DEVICE_TRIP_STOP_TIMEOUT_DEMO_MS,
    FP_CFG_DEVICE_TRIP_STATIONARY_TIMEOUT_MS, FP_CFG_DEVICE_TRIP_STATIONARY_TIMEOUT_DEMO_MS};
static const trip_motion_config_t MOTION = {
    FP_CFG_DEVICE_MOTION_WINDOW_MS, FP_CFG_DEVICE_MOTION_MOVING_RMS_G, FP_CFG_DEVICE_MOTION_MOVING_SPEED_MPS,
    FP_CFG_DEVICE_MOTION_STATIONARY_RMS_G, FP_CFG_DEVICE_MOTION_STATIONARY_SPEED_MPS};

typedef struct {
    trip_fsm_t f;
    uint32_t t;
    int started, ended;
    trip_action_t last;
} sim_t;

static void run(sim_t *s, bool ign, trip_motion_t m, bool demo, uint32_t ms)
{
    for (uint32_t i = 0; i < ms; i += TICK_MS) {
        trip_action_t a = trip_update(&s->f, s->t, ign, m, demo);
        if (a.kind == TRIP_STARTED) s->started++;
        if (a.kind == TRIP_ENDED) s->ended++;
        if (a.kind != TRIP_NO_ACTION) s->last = a;
        s->t += TICK_MS;
    }
}

static sim_t start(uint32_t last_seq)
{
    sim_t s = {0};
    trip_init(&s.f, &CFG, last_seq);
    return s;
}

void setUp(void) {}
void tearDown(void) {}

static void test_classify(void)
{
    TEST_ASSERT_EQUAL(MOTION_MOVING, trip_classify(&MOTION, 0.10f, false, 0));
    TEST_ASSERT_EQUAL(MOTION_MOVING, trip_classify(&MOTION, 0.01f, true, 3.0f)); /* smooth highway */
    TEST_ASSERT_EQUAL(MOTION_STATIONARY, trip_classify(&MOTION, 0.01f, false, 0));
    TEST_ASSERT_EQUAL(MOTION_STATIONARY, trip_classify(&MOTION, 0.01f, true, 0.2f));
    TEST_ASSERT_EQUAL(MOTION_UNKNOWN, trip_classify(&MOTION, 0.03f, false, 0)); /* hysteresis band */
    TEST_ASSERT_EQUAL(MOTION_UNKNOWN, trip_classify(&MOTION, 0.01f, true, 1.0f));
}

/* TODO Day 3 verify: DIP-1 ON -> motion -> DIP-1 OFF -> 10 s (DEMO) -> TRIP_END */
static void test_demo_trip(void)
{
    sim_t s = start(41);
    run(&s, true, MOTION_STATIONARY, true, 1000);
    TEST_ASSERT_EQUAL(TRIP_ARMED, s.f.state);
    run(&s, true, MOTION_MOVING, true, 5000);
    TEST_ASSERT_EQUAL(TRIP_IN_TRIP, s.f.state);
    TEST_ASSERT_EQUAL(1, s.started);
    TEST_ASSERT_EQUAL_UINT32(42, s.last.trip_seq);
    run(&s, false, MOTION_STATIONARY, true, FP_CFG_DEVICE_TRIP_STOP_TIMEOUT_DEMO_MS - 1000);
    TEST_ASSERT_EQUAL(TRIP_STOPPING, s.f.state);
    TEST_ASSERT_EQUAL(0, s.ended);
    run(&s, false, MOTION_STATIONARY, true, 2000);
    TEST_ASSERT_EQUAL(TRIP_IDLE, s.f.state);
    TEST_ASSERT_EQUAL(1, s.ended);
    TEST_ASSERT_EQUAL(TRIP_END_IGNITION_OFF, s.last.reason);
    TEST_ASSERT_EQUAL_UINT32(42, s.last.trip_seq);
}

static void test_stall_and_restart_keeps_the_trip(void)
{
    sim_t s = start(0);
    run(&s, true, MOTION_MOVING, false, 2000);
    run(&s, false, MOTION_STATIONARY, false, FP_CFG_DEVICE_TRIP_STOP_TIMEOUT_MS / 2);
    run(&s, true, MOTION_MOVING, false, 2000);
    TEST_ASSERT_EQUAL(TRIP_IN_TRIP, s.f.state);
    TEST_ASSERT_EQUAL(1, s.started);
    TEST_ASSERT_EQUAL(0, s.ended);
}

static void test_traffic_light_does_not_end_the_trip(void)
{
    sim_t s = start(0);
    run(&s, true, MOTION_MOVING, false, 2000);
    run(&s, true, MOTION_STATIONARY, false, 120000); /* 2 min at a light, ignition on */
    TEST_ASSERT_EQUAL(TRIP_IN_TRIP, s.f.state);
    TEST_ASSERT_EQUAL(0, s.ended);
}

static void test_stationary_timeout(void)
{
    sim_t s = start(7);
    run(&s, true, MOTION_MOVING, true, 2000);
    run(&s, true, MOTION_STATIONARY, true, FP_CFG_DEVICE_TRIP_STATIONARY_TIMEOUT_DEMO_MS + TICK_MS);
    TEST_ASSERT_EQUAL(TRIP_ARMED, s.f.state);
    TEST_ASSERT_EQUAL(1, s.ended);
    TEST_ASSERT_EQUAL(TRIP_END_TIMEOUT, s.last.reason);
    run(&s, true, MOTION_MOVING, true, 1000); /* drives off again: a new trip */
    TEST_ASSERT_EQUAL(2, s.started);
    TEST_ASSERT_EQUAL_UINT32(9, s.last.trip_seq);
}

static void test_ignition_off_while_rolling_waits(void)
{
    sim_t s = start(0);
    run(&s, true, MOTION_MOVING, true, 2000);
    run(&s, false, MOTION_MOVING, true, 60000); /* coasting with the ignition off */
    TEST_ASSERT_EQUAL(TRIP_STOPPING, s.f.state);
    TEST_ASSERT_EQUAL(0, s.ended);
}

static void test_armed_without_motion_returns_to_idle(void)
{
    sim_t s = start(5);
    run(&s, true, MOTION_STATIONARY, false, 5000);
    run(&s, false, MOTION_STATIONARY, false, 1000);
    TEST_ASSERT_EQUAL(TRIP_IDLE, s.f.state);
    TEST_ASSERT_EQUAL(0, s.started);
    TEST_ASSERT_EQUAL(0, s.ended);
    TEST_ASSERT_EQUAL_UINT32(5, s.f.trip_seq);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_classify);
    RUN_TEST(test_demo_trip);
    RUN_TEST(test_stall_and_restart_keeps_the_trip);
    RUN_TEST(test_traffic_light_does_not_end_the_trip);
    RUN_TEST(test_stationary_timeout);
    RUN_TEST(test_ignition_off_while_rolling_waits);
    RUN_TEST(test_armed_without_motion_returns_to_idle);
    return UNITY_END();
}
