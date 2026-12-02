#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "esp_err.h"
#include "can_frame.h"

typedef struct {
    uint32_t rec;         // receive error counter
    uint32_t bus_errors;  // cumulative: bit / stuff / form / CRC errors seen
    uint32_t rx_missed;   // cumulative: frames lost (queue full, FIFO overrun)
    bool running;
} twai_bus_status_t;

// Built-in TWAI in listen-only mode with the bitrate of config/bus_adapter.yaml.
esp_err_t twai_bus_start(void);
bool twai_bus_receive(ba_frame_t *out, uint32_t wait_ms);
void twai_bus_status(twai_bus_status_t *out);

// The controller's mode follows config requests.enabled.
bool twai_bus_listen_only(void);
// requests_send_fn: one extended frame (normal mode only).
int twai_bus_send(void *arg, uint32_t can_id, const uint8_t *data, uint8_t len);
// obd2_send_fn: one 11-bit frame of 8 bytes.
int twai_bus_send_std(void *arg, uint32_t id, const uint8_t data[8]);
