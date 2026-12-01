#include "ring.h"

#include <string.h>

void ring_init(ring_t *r, uint8_t *mem, size_t slot_size, uint32_t capacity)
{
    *r = (ring_t){.mem = mem, .slot_size = slot_size, .capacity = capacity};
}

static uint8_t *slot(const ring_t *r, uint32_t i)
{
    return r->mem + (size_t)((r->first + i) % r->capacity) * r->slot_size;
}

static uint32_t slot_seq(const uint8_t *s)
{
    uint32_t seq;
    memcpy(&seq, s, sizeof seq);
    return seq;
}

bool ring_push(ring_t *r, uint32_t seq, const uint8_t *data, uint16_t len)
{
    if ((size_t)len + RING_SLOT_OVERHEAD > r->slot_size || r->capacity == 0) {
        return false;
    }
    if (r->count == r->capacity) {
        r->first = (r->first + 1) % r->capacity;
        r->count--;
        r->dropped++;
    }
    uint8_t *s = slot(r, r->count);
    memcpy(s, &seq, sizeof seq);
    memcpy(s + 4, &len, sizeof len);
    memcpy(s + RING_SLOT_OVERHEAD, data, len);
    r->count++;
    return true;
}

uint32_t ring_ack(ring_t *r, uint32_t up_to)
{
    uint32_t removed = 0;
    while (r->count > 0 && slot_seq(slot(r, 0)) <= up_to) {
        r->first = (r->first + 1) % r->capacity;
        r->count--;
        removed++;
    }
    return removed;
}

bool ring_get(const ring_t *r, uint32_t i, uint32_t *seq, const uint8_t **data, uint16_t *len)
{
    if (i >= r->count) {
        return false;
    }
    const uint8_t *s = slot(r, i);
    *seq = slot_seq(s);
    memcpy(len, s + 4, sizeof *len);
    if (data) {
        *data = s + RING_SLOT_OVERHEAD;
    }
    return true;
}
