/* Host tests of the NMEA parser on fixtures of NEO-6M, NEO-M8N and NEO-M10. */
#include <math.h>
#include <stdio.h>
#include <string.h>

#include "nmea.h"
#include "unity.h"

#define MAX_LINES 32
#define LINE_LEN 128

typedef struct {
    char lines[MAX_LINES][LINE_LEN];
    int count;
} fixture_t;

static void load(const char *name, fixture_t *fx)
{
    char path[512];
    snprintf(path, sizeof path, "%s/nmea/%s", FIXTURES, name);
    FILE *f = fopen(path, "r");
    TEST_ASSERT_NOT_NULL_MESSAGE(f, path);
    fx->count = 0;
    while (fx->count < MAX_LINES && fgets(fx->lines[fx->count], LINE_LEN, f)) {
        fx->lines[fx->count][strcspn(fx->lines[fx->count], "\r\n")] = '\0';
        fx->count++;
    }
    fclose(f);
    TEST_ASSERT_GREATER_THAN(0, fx->count);
}

/* Every line of a fixture is a valid sentence: parsed or a known other type. */
static void assert_all_valid(const char *name)
{
    fixture_t fx;
    load(name, &fx);
    for (int i = 0; i < fx.count; i++) {
        nmea_sentence_t s;
        nmea_result_t r = nmea_parse(fx.lines[i], &s);
        TEST_ASSERT_TRUE_MESSAGE(r == NMEA_OK || r == NMEA_UNSUPPORTED, fx.lines[i]);
    }
}

static nmea_sentence_t parse_ok(const char *line)
{
    nmea_sentence_t s;
    TEST_ASSERT_EQUAL_INT_MESSAGE(NMEA_OK, nmea_parse(line, &s), line);
    return s;
}

static const char *find(const fixture_t *fx, const char *prefix, int nth)
{
    for (int i = 0; i < fx->count; i++) {
        if (strncmp(fx->lines[i], prefix, strlen(prefix)) == 0 && nth-- == 0) {
            return fx->lines[i];
        }
    }
    TEST_FAIL_MESSAGE(prefix);
    return NULL;
}

void setUp(void) {}
void tearDown(void) {}

static void test_fixtures_are_valid(void)
{
    assert_all_valid("neo6m.nmea");
    assert_all_valid("neo_m8n.nmea");
    assert_all_valid("neo_m10.nmea");
}

static void test_neo6m_no_fix_then_fix(void)
{
    fixture_t fx;
    load("neo6m.nmea", &fx);
    nmea_sentence_t s = parse_ok(find(&fx, "$GPRMC", 0));
    TEST_ASSERT_EQUAL(NMEA_RMC, s.type);
    TEST_ASSERT_FALSE(s.rmc.valid);
    TEST_ASSERT_FALSE(s.rmc.has_position);

    s = parse_ok(find(&fx, "$GPGGA", 0));
    TEST_ASSERT_EQUAL(0, s.gga.quality);
    TEST_ASSERT_FALSE(s.gga.has_position);

    s = parse_ok(find(&fx, "$GPRMC", 1));
    TEST_ASSERT_TRUE(s.rmc.valid);
    TEST_ASSERT_DOUBLE_WITHIN(1e-7, 51.0 + 30.432 / 60.0, s.rmc.lat_deg);
    TEST_ASSERT_DOUBLE_WITHIN(1e-7, -(7.656 / 60.0), s.rmc.lon_deg);
    TEST_ASSERT_FLOAT_WITHIN(1e-4, 0.297f * 0.514444f, s.rmc.speed_mps);
    TEST_ASSERT_FALSE(s.rmc.has_course);

    s = parse_ok(find(&fx, "$GPGGA", 1));
    TEST_ASSERT_EQUAL(1, s.gga.quality);
    TEST_ASSERT_EQUAL(5, s.gga.satellites);
    TEST_ASSERT_FLOAT_WITHIN(1e-4, 1.69f, s.gga.hdop);
    TEST_ASSERT_FLOAT_WITHIN(1e-4, 35.0f, s.gga.altitude_m);
}

static void test_neo_m8n_gn_talker(void)
{
    fixture_t fx;
    load("neo_m8n.nmea", &fx);
    nmea_sentence_t s = parse_ok(find(&fx, "$GNRMC", 0));
    TEST_ASSERT_TRUE(s.rmc.valid);
    TEST_ASSERT_DOUBLE_WITHIN(1e-7, 51.0 + 30.43211 / 60.0, s.rmc.lat_deg);
    TEST_ASSERT_DOUBLE_WITHIN(1e-7, -(7.65622 / 60.0), s.rmc.lon_deg);
    TEST_ASSERT_FLOAT_WITHIN(1e-3, 12.345f * 0.514444f, s.rmc.speed_mps);
    TEST_ASSERT_FLOAT_WITHIN(1e-3, 87.65f, s.rmc.course_deg);

    int64_t ms = 0;
    TEST_ASSERT_TRUE(nmea_utc_to_epoch_ms(&s.rmc.utc, &ms));
    TEST_ASSERT_EQUAL_INT64(1796120100000LL, ms); /* 2026-12-01T10:15:00Z */

    s = parse_ok(find(&fx, "$GNGGA", 0));
    TEST_ASSERT_EQUAL(12, s.gga.satellites);
    TEST_ASSERT_FLOAT_WITHIN(1e-4, 0.79f, s.gga.hdop);
}

static void test_neo_m10_nmea_4_11(void)
{
    fixture_t fx;
    load("neo_m10.nmea", &fx);
    nmea_sentence_t s = parse_ok(find(&fx, "$GNRMC", 0)); /* extra navStatus field */
    TEST_ASSERT_TRUE(s.rmc.valid);
    TEST_ASSERT_EQUAL(0, s.rmc.utc.millis); /* "101501.000" */
    TEST_ASSERT_EQUAL(1, s.rmc.utc.second);
    s = parse_ok(find(&fx, "$GNGGA", 0));
    TEST_ASSERT_EQUAL(18, s.gga.satellites);
}

static void test_bad_input(void)
{
    nmea_sentence_t s;
    /* valid sentence with one character changed: checksum no longer matches */
    TEST_ASSERT_EQUAL(NMEA_BAD_CHECKSUM,
                      nmea_parse("$GPGGA,232343.00,5130.43200,N,00007.65600,W,1,06,1.69,35.0,M,45.4,M,,*7F", &s));
    TEST_ASSERT_EQUAL(NMEA_MALFORMED, nmea_parse("$GPGGA,232343.00,5130.43200,N", &s)); /* cut off */
    TEST_ASSERT_EQUAL(NMEA_MALFORMED, nmea_parse("GPGGA,1*00", &s));                       /* no '$' */
    TEST_ASSERT_EQUAL(NMEA_MALFORMED, nmea_parse("$GPGGA*4", &s));                         /* short sum */
    TEST_ASSERT_EQUAL(NMEA_MALFORMED, nmea_parse("", &s));
}

static void test_unsupported(void)
{
    nmea_sentence_t s;
    TEST_ASSERT_EQUAL(NMEA_UNSUPPORTED, nmea_parse("$PUBX,00*33", &s));        /* proprietary */
    TEST_ASSERT_EQUAL(NMEA_UNSUPPORTED, nmea_parse("$GPTXT,01,01,02,X*15", &s)); /* other type */
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_fixtures_are_valid);
    RUN_TEST(test_neo6m_no_fix_then_fix);
    RUN_TEST(test_neo_m8n_gn_talker);
    RUN_TEST(test_neo_m10_nmea_4_11);
    RUN_TEST(test_bad_input);
    RUN_TEST(test_unsupported);
    return UNITY_END();
}
