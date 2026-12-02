// OBD-II client (ISO 15765-4, J1962 connector) of the bus adapter: polls the
// configured mode 01 PIDs one request at a time, the VIN (mode 09 PID 02)
// over ISO-TP, and decodes the engine ECU's answers. Pure C: the caller
// passes frames and time and a send callback; nothing is allocated.
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "ba_vehicle.h"

#ifdef __cplusplus
extern "C" {
#endif

#define OBD2_MAX_PIDS 16
#define OBD2_ISOTP_MAX 64  // the largest answer we reassemble (VIN: 20 bytes)

// Transmits one 11-bit frame of 8 bytes; 0 on success.
typedef int (*obd2_send_fn)(void *arg, uint32_t id, const uint8_t data[8]);

typedef struct {
    uint32_t request_id;      // functional request (0x7DF)
    uint32_t ecu_request_id;  // physical address of the answering ECU (0x7E0): flow control
    uint32_t response_id;     // its answers (0x7E8)
    uint8_t pids[OBD2_MAX_PIDS];
    int pid_count;
    uint32_t pid_spacing_ms;  // between two requests: period / pid_count
    uint32_t vin_period_ms;
    uint32_t timeout_ms;      // an unanswered request is given up after this
} obd2_config_t;

typedef struct {
    obd2_config_t cfg;
    obd2_send_fn send;
    void *arg;
    int next_pid;
    int64_t next_at_ms;
    int64_t vin_due_ms;
    bool waiting;
    int64_t waiting_since_ms;
    // ISO-TP reception (one session at a time)
    uint8_t rx[OBD2_ISOTP_MAX];
    uint16_t rx_size, rx_len;
    uint8_t rx_next_sn;
    // results not kept in the vehicle state
    char vin[18];
    uint32_t requests, answers, timeouts;
} obd2_ctx_t;

void obd2_init(obd2_ctx_t *c, const obd2_config_t *cfg, obd2_send_fn send, void *arg, int64_t now_ms);
// Sends the next request when it is due (call every few ms).
void obd2_tick(obd2_ctx_t *c, int64_t now_ms);
// Every received frame; answers of the configured ECU update *veh.
// Returns true when something was decoded.
bool obd2_on_frame(obd2_ctx_t *c, ba_vehicle_t *veh, uint32_t id, bool extended, const uint8_t *d, uint8_t len,
                   int64_t now_ms);

#ifdef __cplusplus
}
#endif
