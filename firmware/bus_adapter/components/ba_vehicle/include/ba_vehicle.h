// Vehicle values decoded from the bus (ТЗ §6.14). Pure C: fed with CAN frames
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
    BA_VALUE_COUNT,
} ba_value_id_t;

typedef struct {
    float value;
    int64_t at_ms;
    bool seen;
} ba_value_t;

typedef struct {
    ba_value_t v[BA_VALUE_COUNT];
    int64_t newest_ms;
    bool odometer_high_res;  // VDHR seen: VD no longer overrides it
} ba_vehicle_t;

// J1939 parameter group number of a 29-bit identifier (PDU1: PS is the
// destination address and not part of the PGN).
uint32_t ba_j1939_pgn(uint32_t id);

// Decodes one frame. Returns the number of values updated (0: not a known
// PGN, or every value "not available" / "error" per J1939-71).
int ba_vehicle_feed(ba_vehicle_t *s, uint32_t id, bool extended, const uint8_t *data, uint8_t dlc,
                    int64_t now_ms);

// Values not refreshed within stale_ms are left out.
void ba_vehicle_fill(const ba_vehicle_t *s, int64_t now_ms, uint32_t stale_ms, fleetpulse_v1_VehicleData *out);

#ifdef __cplusplus
}
#endif
