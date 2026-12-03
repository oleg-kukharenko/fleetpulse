// Vehicle values decoded from the bus (spec §6.14). Pure C: fed with CAN frames
// and a monotonic clock, rendered into the protocol message VehicleData.
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "fleetpulse/v1/fleetpulse.pb.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    BA_ENGINE_RPM,
    BA_SPEED_KMH,
    BA_COOLANT_C,
    BA_FUEL_RATE_LPH,
    BA_ENGINE_HOURS,
    BA_FUEL_USED_L,
    BA_ODOMETER_KM,
    BA_FUEL_LEVEL_PCT,
    BA_VALUE_COUNT,
} ba_value_id_t;

typedef struct {
    float value;
    int64_t at_ms;
    bool seen;
} ba_value_t;

#define BA_DTC_KEPT 8
#define BA_BAM_MAX 64  // DM1 payloads up to 15 codes

typedef struct {
    uint32_t spn;
    uint8_t fmi, oc;
} ba_dtc_t;

typedef struct {
    fleetpulse_v1_VehicleBus bus;  // the protocol the values come from (set by the owner of the state)
    ba_value_t v[BA_VALUE_COUNT];
    int64_t newest_ms;
    bool odometer_high_res;  // VDHR seen: VD no longer overrides it
    // DM1 (active codes): from a single frame or a BAM session
    int64_t dm1_at_ms;        // 0: never seen
    uint8_t dm1_lamps;
    uint8_t dtc_count;
    ba_dtc_t dtc[BA_DTC_KEPT];
    // BAM being received (broadcast transport, J1939-21)
    uint32_t bam_pgn;         // 0: none
    uint8_t bam_sa, bam_packets, bam_next;
    uint16_t bam_size;
    uint8_t bam_buf[BA_BAM_MAX];
} ba_vehicle_t;

// J1939 parameter group number of a 29-bit identifier (PDU1: PS is the
// destination address and not part of the PGN).
uint32_t ba_j1939_pgn(uint32_t id);

// Decodes one frame. Returns the number of values updated (0: not a known
// PGN, or every value "not available" / "error" per J1939-71).
int ba_vehicle_feed(ba_vehicle_t *s, uint32_t id, bool extended, const uint8_t *data, uint8_t dlc,
                    int64_t now_ms);

// Sets one value decoded elsewhere (OBD-II answers).
void ba_vehicle_set(ba_vehicle_t *s, ba_value_id_t id, float value, int64_t now_ms);
// Sets the diagnostic summary decoded elsewhere (OBD-II PID 0x01: MIL and DTC count).
void ba_vehicle_set_dtcs(ba_vehicle_t *s, uint8_t count, uint8_t lamps, int64_t now_ms);

// Values not refreshed within stale_ms are left out; the cumulative counters
// (engine hours, fuel used, odometer) and DM1 within counter_stale_ms — they
// come once per request interval or once a second.
void ba_vehicle_fill(const ba_vehicle_t *s, int64_t now_ms, uint32_t stale_ms, uint32_t counter_stale_ms,
                     fleetpulse_v1_VehicleData *out);

#ifdef __cplusplus
}
#endif
