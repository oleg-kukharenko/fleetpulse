// One CAN frame as the adapter passes it between the controller, the
// decoders and the web page.
#pragma once

#include <stdbool.h>
#include <stdint.h>

typedef struct {
    uint32_t id;    // 11- or 29-bit identifier
    bool extended;  // 29-bit (J1939)
    bool rtr;
    uint8_t dlc;    // 0..8
    uint8_t data[8];
} ba_frame_t;

// Controller state for one statistics period.
typedef struct {
    bool running;        // the controller is on the bus
    bool message_error;  // bus errors seen (bit, stuff, form, CRC): wrong bit rate, wiring
    bool rx_overflow;    // frames lost: the reader is too slow
} ba_bus_diag_t;
