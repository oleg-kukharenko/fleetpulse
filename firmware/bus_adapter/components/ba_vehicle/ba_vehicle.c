// J1939-71 decoding of the broadcast parameter groups the adapter reports.
// Scaling and "not available" ranges per J1939-71: 1 byte valid 0..250,
// 2 bytes 0..64255 (0xFAFF), 4 bytes 0..4211081215 (0xFAFFFFFF).
#include "ba_vehicle.h"

#include <string.h>

#define PGN_EEC1 61444u   // engine speed
#define PGN_CCVS 65265u   // wheel-based vehicle speed
#define PGN_ET1 65262u    // engine coolant temperature
#define PGN_LFE 65266u    // fuel rate
#define PGN_HOURS 65253u  // total engine hours
#define PGN_LFC 65257u    // total fuel used
#define PGN_VDHR 65217u   // high resolution total vehicle distance
#define PGN_VD 65248u     // total vehicle distance

uint32_t ba_j1939_pgn(uint32_t id) {
    uint32_t pf = (id >> 16) & 0xFF;
    uint32_t pgn = (id >> 8) & 0x3FFFF;  // EDP, DP, PF, PS
    if (pf < 240) pgn &= 0x3FF00;        // PDU1: destination-specific
    return pgn;
}

static bool u8(const uint8_t *d, int i, uint8_t dlc, uint32_t *out) {
    if (i + 1 > dlc || d[i] > 0xFA) return false;
    *out = d[i];
    return true;
}

static bool u16(const uint8_t *d, int i, uint8_t dlc, uint32_t *out) {
    if (i + 2 > dlc) return false;
    uint32_t v = (uint32_t)d[i] | ((uint32_t)d[i + 1] << 8);  // little-endian
    if (v > 0xFAFF) return false;
    *out = v;
    return true;
}

static bool u32(const uint8_t *d, int i, uint8_t dlc, uint32_t *out) {
    if (i + 4 > dlc) return false;
    uint32_t v = (uint32_t)d[i] | ((uint32_t)d[i + 1] << 8) | ((uint32_t)d[i + 2] << 16) | ((uint32_t)d[i + 3] << 24);
    if (v > 0xFAFFFFFFu) return false;
    *out = v;
    return true;
}

static int set(ba_vehicle_t *s, ba_value_id_t id, float value, int64_t now_ms) {
    s->v[id] = (ba_value_t){.value = value, .at_ms = now_ms, .seen = true};
    s->newest_ms = now_ms;
    return 1;
}

int ba_vehicle_feed(ba_vehicle_t *s, uint32_t id, bool extended, const uint8_t *d, uint8_t dlc, int64_t now_ms) {
    if (!extended) return 0;  // J1939 uses 29-bit identifiers only
    uint32_t raw;
    int n = 0;
    switch (ba_j1939_pgn(id)) {
    case PGN_EEC1:  // SPN 190, bytes 4-5, 0.125 rpm/bit
        if (u16(d, 3, dlc, &raw)) n += set(s, BA_ENGINE_RPM, (float)raw * 0.125f, now_ms);
        break;
    case PGN_CCVS:  // SPN 84, bytes 2-3, 1/256 km/h per bit
        if (u16(d, 1, dlc, &raw)) n += set(s, BA_SPEED_KMH, (float)raw / 256.0f, now_ms);
        break;
    case PGN_ET1:  // SPN 110, byte 1, 1 °C/bit, offset -40
        if (u8(d, 0, dlc, &raw)) n += set(s, BA_COOLANT_C, (float)raw - 40.0f, now_ms);
        break;
    case PGN_LFE:  // SPN 183, bytes 1-2, 0.05 L/h per bit
        if (u16(d, 0, dlc, &raw)) n += set(s, BA_FUEL_RATE_LPH, (float)raw * 0.05f, now_ms);
        break;
    case PGN_HOURS:  // SPN 247, bytes 1-4, 0.05 h/bit
        if (u32(d, 0, dlc, &raw)) n += set(s, BA_ENGINE_HOURS, (float)raw * 0.05f, now_ms);
        break;
    case PGN_LFC:  // SPN 250, bytes 5-8, 0.5 L/bit
        if (u32(d, 4, dlc, &raw)) n += set(s, BA_FUEL_USED_L, (float)raw * 0.5f, now_ms);
        break;
    case PGN_VDHR:  // SPN 917, bytes 1-4, 5 m/bit
        if (u32(d, 0, dlc, &raw)) {
            s->odometer_high_res = true;
            n += set(s, BA_ODOMETER_KM, (float)raw * 0.005f, now_ms);
        }
        break;
    case PGN_VD:  // SPN 245, bytes 5-8, 0.125 km/bit; VDHR wins when present
        if (!s->odometer_high_res && u32(d, 4, dlc, &raw)) n += set(s, BA_ODOMETER_KM, (float)raw * 0.125f, now_ms);
        break;
    default:
        break;
    }
    return n;
}

static void put(const ba_vehicle_t *s, ba_value_id_t id, int64_t now_ms, uint32_t stale_ms, bool *has, float *v) {
    const ba_value_t *x = &s->v[id];
    *has = x->seen && now_ms - x->at_ms <= (int64_t)stale_ms;
    *v = *has ? x->value : 0.0f;
}

void ba_vehicle_fill(const ba_vehicle_t *s, int64_t now_ms, uint32_t stale_ms, fleetpulse_v1_VehicleData *out) {
    out->bus = fleetpulse_v1_VehicleBus_J1939;
    out->age_ms = s->newest_ms > 0 && now_ms >= s->newest_ms ? (uint32_t)(now_ms - s->newest_ms) : 0;
    put(s, BA_ENGINE_RPM, now_ms, stale_ms, &out->has_engine_rpm, &out->engine_rpm);
    put(s, BA_SPEED_KMH, now_ms, stale_ms, &out->has_speed_kmh, &out->speed_kmh);
    put(s, BA_COOLANT_C, now_ms, stale_ms, &out->has_coolant_c, &out->coolant_c);
    put(s, BA_FUEL_RATE_LPH, now_ms, stale_ms, &out->has_fuel_rate_lph, &out->fuel_rate_lph);
    put(s, BA_ENGINE_HOURS, now_ms, stale_ms, &out->has_engine_hours, &out->engine_hours);
    put(s, BA_FUEL_USED_L, now_ms, stale_ms, &out->has_fuel_used_l, &out->fuel_used_l);
    put(s, BA_ODOMETER_KM, now_ms, stale_ms, &out->has_odometer_km, &out->odometer_km);
}
