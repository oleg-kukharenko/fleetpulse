// Adapter state shared by the bus task, BLE and the web page: decoded
// vehicle values, bus statistics, the last received frames, self-test result.
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "ba_config_gen.h"
#include "fleetpulse/v1/fleetpulse.pb.h"
#include "mcp2515.h"

#define BA_FRAMES_KEPT BA_CFG_BUS_ADAPTER_WIFI_HTTP_FRAMES_KEPT

typedef struct {
    mcp2515_frame_t f;
    int64_t at_ms;
} ba_frame_rec_t;

typedef struct {
    uint32_t frames_total;
    uint32_t frames_per_s;
    uint8_t eflg, rec;
    uint8_t opmode;          // MCP2515 CANSTAT.OPMOD
    uint32_t message_errors; // stats periods with malformed frames seen (MERRF)
    uint32_t rx_overflows;   // stats periods with lost frames
    bool selftest_pass;
    int selftest_failed;
    ba_frame_rec_t frames[BA_FRAMES_KEPT];  // newest first
    int frames_n;
} ba_status_t;

void status_init(void);
void status_selftest(bool pass, int failed);
// One received frame: decoder, totals, the frame log.
void status_frame(const mcp2515_frame_t *f);
// Per stats period: rate and controller error state.
void status_period(uint32_t frames_per_s, uint8_t eflg, uint8_t rec, const mcp2515_diag_t *diag);
// VehicleData for BLE / the page (values older than the stale limit left out).
void status_vehicle(fleetpulse_v1_VehicleData *out);
void status_copy(ba_status_t *out);
int64_t status_now_ms(void);
