/*
 * Cross-language protocol check (TODO Day 3 "encode in firmware -> decode in
 * Go"): nanopb must produce exactly the bytes the backend produces for the
 * same messages, the .hex files of proto/testdata/golden (written by pkg/wire).
 */
#include <stdio.h>
#include <string.h>

#include "fleetpulse/v1/fleetpulse.pb.h"
#include "pb_decode.h"
#include "pb_encode.h"
#include "unity.h"

#define MAX_BYTES 256

static size_t load_golden(const char *name, uint8_t *out)
{
    char path[512], hex[2 * MAX_BYTES + 2];
    snprintf(path, sizeof path, "%s/%s.hex", GOLDEN, name);
    FILE *f = fopen(path, "r");
    TEST_ASSERT_NOT_NULL_MESSAGE(f, path);
    TEST_ASSERT_NOT_NULL(fgets(hex, sizeof hex, f));
    fclose(f);
    size_t n = strcspn(hex, "\r\n") / 2;
    for (size_t i = 0; i < n; i++) {
        unsigned v;
        TEST_ASSERT_EQUAL(1, sscanf(&hex[2 * i], "%2x", &v));
        out[i] = (uint8_t)v;
    }
    return n;
}

static size_t encode(const pb_msgdesc_t *fields, const void *msg, uint8_t *buf)
{
    pb_ostream_t s = pb_ostream_from_buffer(buf, MAX_BYTES);
    TEST_ASSERT_TRUE_MESSAGE(pb_encode(&s, fields, msg), PB_GET_ERROR(&s));
    return s.bytes_written;
}

static void assert_golden(const char *name, const pb_msgdesc_t *fields, const void *msg)
{
    uint8_t want[MAX_BYTES], got[MAX_BYTES];
    size_t n_want = load_golden(name, want);
    size_t n_got = encode(fields, msg, got);
    TEST_ASSERT_EQUAL_size_t_MESSAGE(n_want, n_got, name);
    TEST_ASSERT_EQUAL_HEX8_ARRAY_MESSAGE(want, got, n_want, name);
}

static fleetpulse_v1_GpsFix fix(float speed, float heading)
{
    fleetpulse_v1_GpsFix g = fleetpulse_v1_GpsFix_init_zero;
    g.lat = 51.5072;
    g.lon = -0.1276;
    g.alt_m = 35;
    g.speed_mps = speed;
    g.heading_deg = heading;
    g.satellites = 6;
    g.hdop = 1.5f;
    return g;
}

void setUp(void) {}
void tearDown(void) {}

static void test_event_impact(void)
{
    fleetpulse_v1_Event e = fleetpulse_v1_Event_init_zero;
    e.seq = 101;
    e.seq_epoch = 0xA1B2C3D4;
    e.uptime_ms = 123456789;
    e.type = fleetpulse_v1_EventType_IMPACT;
    e.severity = fleetpulse_v1_Severity_CRITICAL;
    e.peak_g = 2.5f;
    e.axis = fleetpulse_v1_Axis_MAGNITUDE;
    e.demo_mode = true;
    e.trip_seq = 7;
    e.boot_id = 3;
    assert_golden("event_impact", fleetpulse_v1_Event_fields, &e);
}

static void test_event_trip_end(void)
{
    fleetpulse_v1_Event e = fleetpulse_v1_Event_init_zero;
    e.seq = 102;
    e.seq_epoch = 0xA1B2C3D4;
    e.uptime_ms = 123999000;
    e.type = fleetpulse_v1_EventType_TRIP_END;
    e.severity = fleetpulse_v1_Severity_INFO;
    e.trip_seq = 7;
    e.has_gps = true;
    e.gps = fix(0.25f, 0);
    strcpy(e.reason, "IGNITION_OFF");
    e.boot_id = 3;
    assert_golden("event_trip_end", fleetpulse_v1_Event_fields, &e);
}

static void test_summary_in_trip_and_decode(void)
{
    fleetpulse_v1_Summary s = fleetpulse_v1_Summary_init_zero;
    s.seq = 4242;
    s.uptime_ms = 123500000;
    s.window_ms = 1000;
    s.a_long_mean = -0.125f;
    s.a_long_min = -0.5f;
    s.a_long_max = 0.25f;
    s.a_lat_mean = 0.0625f;
    s.a_lat_min = -0.25f;
    s.a_lat_max = 0.375f;
    s.a_peak = 0.75f;
    s.yaw_rate_dps = -3.5f;
    s.samples = 100;
    s.has_gps = true;
    s.gps = fix(11.5f, 90);
    s.ignition = true;
    s.trip_state = fleetpulse_v1_TripState_IN_TRIP;
    s.trip_seq = 7;
    s.calibrated = true;
    s.boot_id = 3;
    assert_golden("summary_in_trip", fleetpulse_v1_Summary_fields, &s);

    uint8_t bytes[MAX_BYTES];
    size_t n = load_golden("summary_in_trip", bytes);
    fleetpulse_v1_Summary d = fleetpulse_v1_Summary_init_zero;
    pb_istream_t in = pb_istream_from_buffer(bytes, n);
    TEST_ASSERT_TRUE(pb_decode(&in, fleetpulse_v1_Summary_fields, &d));
    TEST_ASSERT_EQUAL_MEMORY(&s, &d, sizeof s);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_event_impact);
    RUN_TEST(test_event_trip_end);
    RUN_TEST(test_summary_in_trip_and_decode);
    return UNITY_END();
}
