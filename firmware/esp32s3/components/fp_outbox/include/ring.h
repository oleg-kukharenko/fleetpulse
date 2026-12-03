/*
 * Fixed-slot ring of encoded records with increasing sequence numbers: the
 * storage of the device outbox (spec §6.10). Pure C, host-tested; the caller
 * provides memory (PSRAM on the device) and locking.
 *
 * Slot layout: [u32 seq][u16 len][len bytes], slot_size >= 6 + max len.
 * A push into a full ring evicts the oldest record (counted in dropped).
 */
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define RING_SLOT_OVERHEAD 6

typedef struct {
    uint8_t *mem;
    size_t slot_size;
    uint32_t capacity;
    uint32_t first;   /* slot of the oldest record */
    uint32_t count;
    uint32_t dropped; /* evicted without an ACK */
} ring_t;

/* mem holds capacity * slot_size bytes. */
void ring_init(ring_t *r, uint8_t *mem, size_t slot_size, uint32_t capacity);

/* false only when len does not fit a slot. seq must grow. */
bool ring_push(ring_t *r, uint32_t seq, const uint8_t *data, uint16_t len);

/* Remove the leading records with seq <= up_to; returns how many. */
uint32_t ring_ack(ring_t *r, uint32_t up_to);

/* Record i (0 = oldest); false when i >= count. data may be NULL. */
bool ring_get(const ring_t *r, uint32_t i, uint32_t *seq, const uint8_t **data, uint16_t *len);
