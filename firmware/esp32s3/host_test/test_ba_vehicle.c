/* Bus adapter J1939 decoder (firmware/bus_adapter/components/ba_vehicle) on
 * frames recorded from the CANLOG stand generator (bus B, 2026-12-02). */
#include <string.h>

#include "ba_vehicle.h"
#include "unity.h"

static ba_vehicle_t s;

void setUp(void) { memset(&s, 0, sizeof s); }
void tearDown(void) {}

static void feed(uint32_t id, const uint8_t d[8], int64_t t) { ba_vehicle_feed(&s, id, true, d, 8, t); }

static void test_pgn_pdu1_drops_destination(void) {
    TEST_ASSERT_EQUAL_UINT32(59904, ba_j1939_pgn(0x18EA00F9));  // request to 0x00
    TEST_ASSERT_EQUAL_UINT32(61444, ba_j1939_pgn(0x0CF00400));  // EEC1 (PDU2)
    TEST_ASSERT_EQUAL_UINT32(60416, ba_j1939_pgn(0x1CECFF00));  // TP.CM to global
}

static void test_broadcast_values(void) {
    const uint8_t eec1[8] = {0xFF, 0xFF, 0xFF, 0x80, 0x25, 0xFF, 0xFF, 0xFF};  // 0x2580 x 0.125
    const uint8_t hours[8] = {0x9F, 0xB7, 0x05, 0x00, 0xFF, 0xFF, 0xFF, 0xFF}; // ecu-sim answer
    feed(0x0CF00400, eec1, 1000);
    feed(0x18FEE500, hours, 1000);
    fleetpulse_v1_VehicleData v = fleetpulse_v1_VehicleData_init_zero;
    ba_vehicle_fill(&s, 1000, 5000, 150000, &v);
    TEST_ASSERT_TRUE(v.has_engine_rpm);
    TEST_ASSERT_EQUAL_FLOAT(1200.0f, v.engine_rpm);
    TEST_ASSERT_TRUE(v.has_engine_hours);
    TEST_ASSERT_FLOAT_WITHIN(0.01f, 18734.35f, v.engine_hours);
    TEST_ASSERT_FALSE(v.has_coolant_c);
}

static void test_not_available_is_skipped(void) {
    const uint8_t na[8] = {0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF};
    TEST_ASSERT_EQUAL_INT(0, ba_vehicle_feed(&s, 0x0CF00400, true, na, 8, 10));
}

static void test_counters_outlive_fast_values(void) {
    const uint8_t eec1[8] = {0xFF, 0xFF, 0xFF, 0x80, 0x25, 0xFF, 0xFF, 0xFF};
    const uint8_t hours[8] = {0x9F, 0xB7, 0x05, 0x00, 0xFF, 0xFF, 0xFF, 0xFF};
    feed(0x0CF00400, eec1, 0);
    feed(0x18FEE500, hours, 0);
    fleetpulse_v1_VehicleData v = fleetpulse_v1_VehicleData_init_zero;
    ba_vehicle_fill(&s, 60000, 5000, 150000, &v);  // a minute later, before the next request
    TEST_ASSERT_FALSE(v.has_engine_rpm);
    TEST_ASSERT_TRUE(v.has_engine_hours);
}

static void test_dm1_over_bam(void) {
    // BAM: 14 bytes, 2 packets, PGN 65226; lamps 04 FF, three codes
    const uint8_t cm[8] = {0x20, 0x0E, 0x00, 0x02, 0xFF, 0xCA, 0xFE, 0x00};
    const uint8_t dt1[8] = {0x01, 0x04, 0xFF, 0x64, 0x00, 0x01, 0x01, 0x6E};
    const uint8_t dt2[8] = {0x02, 0x00, 0x00, 0x01, 0xBE, 0x00, 0x02, 0x01};
    feed(0x1CECFF00, cm, 100);
    feed(0x1CEBFF00, dt1, 150);
    feed(0x1CEBFF00, dt2, 200);
    TEST_ASSERT_EQUAL_UINT8(3, s.dtc_count);
    TEST_ASSERT_EQUAL_UINT32(100, s.dtc[0].spn);  // oil pressure
    TEST_ASSERT_EQUAL_UINT8(1, s.dtc[0].fmi);
    TEST_ASSERT_EQUAL_UINT32(110, s.dtc[1].spn);  // coolant temperature
    TEST_ASSERT_EQUAL_UINT8(0, s.dtc[1].fmi);
    TEST_ASSERT_EQUAL_UINT32(190, s.dtc[2].spn);  // engine speed
    TEST_ASSERT_EQUAL_UINT8(2, s.dtc[2].fmi);
    fleetpulse_v1_VehicleData v = fleetpulse_v1_VehicleData_init_zero;
    ba_vehicle_fill(&s, 300, 5000, 150000, &v);
    TEST_ASSERT_EQUAL_UINT32(3, v.active_dtcs);
    TEST_ASSERT_EQUAL_UINT32(0x04, v.dm1_lamps);  // amber warning lamp on
}

static void test_bam_out_of_order_is_dropped(void) {
    const uint8_t cm[8] = {0x20, 0x0E, 0x00, 0x02, 0xFF, 0xCA, 0xFE, 0x00};
    const uint8_t dt2[8] = {0x02, 0x00, 0x00, 0x01, 0xBE, 0x00, 0x02, 0x01};
    feed(0x1CECFF00, cm, 100);
    feed(0x1CEBFF00, dt2, 150);  // packet 1 lost
    TEST_ASSERT_EQUAL_UINT8(0, s.dtc_count);
    TEST_ASSERT_EQUAL_INT64(0, s.dm1_at_ms);
}

int main(void) {
    UNITY_BEGIN();
    RUN_TEST(test_pgn_pdu1_drops_destination);
    RUN_TEST(test_broadcast_values);
    RUN_TEST(test_not_available_is_skipped);
    RUN_TEST(test_counters_outlive_fast_values);
    RUN_TEST(test_dm1_over_bam);
    RUN_TEST(test_bam_out_of_order_is_dropped);
    return UNITY_END();
}
