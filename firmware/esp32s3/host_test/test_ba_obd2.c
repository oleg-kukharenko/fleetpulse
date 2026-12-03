/* Bus adapter OBD-II client (firmware/bus_adapter/components/ba_obd2):
 * requests, mode 01 decoding (SAE J1979) and the VIN over ISO-TP. Frames
 * typed by hand. */
#include <string.h>

#include "ba_obd2.h"
#include "unity.h"

static obd2_ctx_t c;
static ba_vehicle_t veh;
static struct {
    uint32_t id;
    uint8_t d[8];
} sent[8];
static int nsent;

static int capture(void *arg, uint32_t id, const uint8_t d[8]) {
    (void)arg;
    if (nsent < 8) {
        sent[nsent].id = id;
        memcpy(sent[nsent].d, d, 8);
    }
    nsent++;
    return 0;
}

void setUp(void) {
    memset(&veh, 0, sizeof veh);
    nsent = 0;
    obd2_config_t cfg = {.request_id = 0x7DF, .ecu_request_id = 0x7E0, .response_id = 0x7E8,
                         .pids = {0x0C, 0x0D}, .pid_count = 2, .pid_spacing_ms = 500,
                         .vin_period_ms = 60000, .timeout_ms = 150};
    obd2_init(&c, &cfg, capture, NULL, 0);
}
void tearDown(void) {}

static bool rx(const uint8_t d[8], int64_t t) { return obd2_on_frame(&c, &veh, 0x7E8, false, d, 8, t); }

static void test_vin_first_then_pids_in_turn(void) {
    obd2_tick(&c, 0);
    TEST_ASSERT_EQUAL_INT(1, nsent);
    TEST_ASSERT_EQUAL_HEX32(0x7DF, sent[0].id);
    const uint8_t vin_req[8] = {0x02, 0x09, 0x02, 0x55, 0x55, 0x55, 0x55, 0x55};
    TEST_ASSERT_EQUAL_HEX8_ARRAY(vin_req, sent[0].d, 8);
    obd2_tick(&c, 200);  // timed out (150 ms), but the spacing (500 ms) is not over
    TEST_ASSERT_EQUAL_INT(1, nsent);
    obd2_tick(&c, 500);
    obd2_tick(&c, 1000);
    TEST_ASSERT_EQUAL_INT(3, nsent);
    TEST_ASSERT_EQUAL_HEX8(0x0C, sent[1].d[2]);
    TEST_ASSERT_EQUAL_HEX8(0x0D, sent[2].d[2]);
    TEST_ASSERT_EQUAL_UINT32(2, c.timeouts);
}

static void test_mode01_answers(void) {
    const uint8_t rpm[8] = {0x04, 0x41, 0x0C, 0x12, 0xC0, 0x55, 0x55, 0x55};    // 0x12C0 / 4 = 1200
    const uint8_t speed[8] = {0x03, 0x41, 0x0D, 0x3C, 0x55, 0x55, 0x55, 0x55};  // 60 km/h
    const uint8_t odo[8] = {0x06, 0x41, 0xA6, 0x00, 0x12, 0xD6, 0x87, 0x55};    // 1234567 / 10
    const uint8_t mil[8] = {0x06, 0x41, 0x01, 0x82, 0x07, 0xE5, 0x00, 0x55};    // MIL on, 2 codes
    TEST_ASSERT_TRUE(rx(rpm, 10));
    TEST_ASSERT_TRUE(rx(speed, 10));
    TEST_ASSERT_TRUE(rx(odo, 10));
    TEST_ASSERT_TRUE(rx(mil, 10));
    TEST_ASSERT_EQUAL_FLOAT(1200.0f, veh.v[BA_ENGINE_RPM].value);
    TEST_ASSERT_EQUAL_FLOAT(60.0f, veh.v[BA_SPEED_KMH].value);
    TEST_ASSERT_FLOAT_WITHIN(0.05f, 123456.7f, veh.v[BA_ODOMETER_KM].value);
    TEST_ASSERT_EQUAL_UINT8(2, veh.dtc_count);
    TEST_ASSERT_EQUAL_HEX8(0x40, veh.dm1_lamps);
}

static void test_other_ids_and_negative_answers_are_ignored(void) {
    const uint8_t rpm[8] = {0x04, 0x41, 0x0C, 0x12, 0xC0, 0x55, 0x55, 0x55};
    TEST_ASSERT_FALSE(obd2_on_frame(&c, &veh, 0x7E9, false, rpm, 8, 0));  // transmission ECU
    TEST_ASSERT_FALSE(obd2_on_frame(&c, &veh, 0x7E8, true, rpm, 8, 0));   // 29-bit
    const uint8_t neg[8] = {0x03, 0x7F, 0x01, 0x12, 0x55, 0x55, 0x55, 0x55};
    TEST_ASSERT_FALSE(rx(neg, 0));
    TEST_ASSERT_FALSE(veh.v[BA_ENGINE_RPM].seen);
}

static void test_vin_over_isotp_sends_flow_control(void) {
    obd2_tick(&c, 0);  // VIN request
    // 49 02 01 + "NM0GE7SX6PA418230" (synthetic) = 20 bytes
    const uint8_t ff[8] = {0x10, 0x14, 0x49, 0x02, 0x01, 'N', 'M', '0'};
    const uint8_t cf1[8] = {0x21, 'G', 'E', '7', 'S', 'X', '6', 'P'};
    const uint8_t cf2[8] = {0x22, 'A', '4', '1', '8', '2', '3', '0'};
    TEST_ASSERT_FALSE(rx(ff, 5));
    TEST_ASSERT_EQUAL_INT(2, nsent);
    TEST_ASSERT_EQUAL_HEX32(0x7E0, sent[1].id);  // flow control to the ECU's physical address
    TEST_ASSERT_EQUAL_HEX8(0x30, sent[1].d[0]);
    TEST_ASSERT_FALSE(rx(cf1, 8));
    TEST_ASSERT_TRUE(rx(cf2, 11));
    TEST_ASSERT_EQUAL_STRING("NM0GE7SX6PA418230", c.vin);
    TEST_ASSERT_FALSE(c.waiting);
}

static void test_isotp_out_of_order_drops_the_session(void) {
    const uint8_t ff[8] = {0x10, 0x14, 0x49, 0x02, 0x01, 'N', 'M', '0'};
    const uint8_t cf2[8] = {0x22, 'A', '4', '1', '8', '2', '3', '0'};
    rx(ff, 0);
    TEST_ASSERT_FALSE(rx(cf2, 1));
    TEST_ASSERT_EQUAL_STRING("", c.vin);
}

int main(void) {
    UNITY_BEGIN();
    RUN_TEST(test_vin_first_then_pids_in_turn);
    RUN_TEST(test_mode01_answers);
    RUN_TEST(test_other_ids_and_negative_answers_are_ignored);
    RUN_TEST(test_vin_over_isotp_sends_flow_control);
    RUN_TEST(test_isotp_out_of_order_drops_the_session);
    return UNITY_END();
}
