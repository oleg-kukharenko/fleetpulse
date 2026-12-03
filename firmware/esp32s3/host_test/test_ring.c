/* Host tests of the outbox ring (spec §6.10). */
#include <stdio.h>
#include <string.h>

#include "ring.h"
#include "unity.h"

#define CAP 4
#define SLOT (RING_SLOT_OVERHEAD + 8)

static uint8_t mem[CAP * SLOT];
static ring_t r;

void setUp(void)
{
    memset(mem, 0xAA, sizeof mem);
    ring_init(&r, mem, SLOT, CAP);
}
void tearDown(void) {}

static void push(uint32_t seq)
{
    char data[8];
    int n = snprintf(data, sizeof data, "r%u", (unsigned)seq);
    TEST_ASSERT_TRUE(ring_push(&r, seq, (const uint8_t *)data, (uint16_t)n));
}

static uint32_t seq_at(uint32_t i)
{
    uint32_t seq;
    uint16_t len;
    TEST_ASSERT_TRUE(ring_get(&r, i, &seq, NULL, &len));
    return seq;
}

static void test_push_get_in_order(void)
{
    push(10);
    push(11);
    TEST_ASSERT_EQUAL_UINT32(2, r.count);
    const uint8_t *d;
    uint32_t seq;
    uint16_t len;
    TEST_ASSERT_TRUE(ring_get(&r, 1, &seq, &d, &len));
    TEST_ASSERT_EQUAL_UINT32(11, seq);
    TEST_ASSERT_EQUAL_MEMORY("r11", d, len);
    TEST_ASSERT_FALSE(ring_get(&r, 2, &seq, &d, &len));
}

static void test_overflow_evicts_oldest(void)
{
    for (uint32_t s = 1; s <= CAP + 2; s++) {
        push(s);
    }
    TEST_ASSERT_EQUAL_UINT32(CAP, r.count);
    TEST_ASSERT_EQUAL_UINT32(2, r.dropped);
    TEST_ASSERT_EQUAL_UINT32(3, seq_at(0));
    TEST_ASSERT_EQUAL_UINT32(CAP + 2, seq_at(CAP - 1));
}

static void test_ack_removes_prefix_only(void)
{
    push(5);
    push(6);
    push(7);
    TEST_ASSERT_EQUAL_UINT32(0, ring_ack(&r, 4));
    TEST_ASSERT_EQUAL_UINT32(2, ring_ack(&r, 6));
    TEST_ASSERT_EQUAL_UINT32(7, seq_at(0));
    TEST_ASSERT_EQUAL_UINT32(0, ring_ack(&r, 6)); /* a repeated ACK is harmless */
    TEST_ASSERT_EQUAL_UINT32(1, ring_ack(&r, 100));
    TEST_ASSERT_EQUAL_UINT32(0, r.count);
}

static void test_wraps_around(void)
{
    for (uint32_t s = 1; s <= 3; s++) push(s);
    ring_ack(&r, 2);
    for (uint32_t s = 4; s <= 6; s++) push(s); /* slots wrap past the end */
    TEST_ASSERT_EQUAL_UINT32(4, r.count);
    for (uint32_t i = 0; i < 4; i++) {
        TEST_ASSERT_EQUAL_UINT32(3 + i, seq_at(i));
    }
    TEST_ASSERT_EQUAL_UINT32(0, r.dropped);
}

static void test_oversized_record_rejected(void)
{
    uint8_t big[SLOT] = {0};
    TEST_ASSERT_FALSE(ring_push(&r, 1, big, SLOT - RING_SLOT_OVERHEAD + 1));
    TEST_ASSERT_EQUAL_UINT32(0, r.count);
}

int main(void)
{
    UNITY_BEGIN();
    RUN_TEST(test_push_get_in_order);
    RUN_TEST(test_overflow_evicts_oldest);
    RUN_TEST(test_ack_removes_prefix_only);
    RUN_TEST(test_wraps_around);
    RUN_TEST(test_oversized_record_rejected);
    return UNITY_END();
}
