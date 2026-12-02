#pragma once

#include <stdint.h>

// Transmits one 29-bit frame; 0 on success (j1939req send callback).
typedef int (*requests_send_fn)(void *arg, uint32_t can_id, const uint8_t *data, uint8_t len);

void requests_init(requests_send_fn send, void *arg, int64_t now_ms);
// Every received frame (the answer sessions are recognised inside).
void requests_on_frame(uint32_t id, const uint8_t *data, uint8_t len, int64_t now_ms);
// Every requests.tick_ms: timers, results, the next due request.
void requests_tick(int64_t now_ms);
