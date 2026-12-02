// Bit timing of the MCP2515 (datasheet §5): TQ = 2 (BRP + 1) / Fosc,
// bit = SYNC(1) + PROP + PS1 + PS2 TQ, PROP/PS1 1..8, PS2 2..8,
// PROP + PS1 >= PS2, PS2 > SJW. Pure C: no ESP-IDF dependency.
#include <math.h>

#include "mcp2515.h"

bool mcp2515_timing(uint32_t crystal_hz, uint32_t bitrate_bps, float sample_point_pct,
                    uint8_t sjw_tq, mcp2515_timing_t *out) {
    if (bitrate_bps == 0 || sjw_tq < 1 || sjw_tq > 4) return false;
    bool found = false;
    float best_err = 1e9f;
    // More TQ per bit first: finer sample point placement.
    for (int tq = 25; tq >= 8; tq--) {
        uint32_t div = 2u * bitrate_bps * (uint32_t)tq;
        if (crystal_hz % div != 0) continue;
        uint32_t brp = crystal_hz / div - 1;
        if (brp > 63) continue;
        int ps2 = (int)lroundf((float)tq * (100.0f - sample_point_pct) / 100.0f);
        if (ps2 < 2) ps2 = 2;
        if (ps2 <= sjw_tq) ps2 = sjw_tq + 1;
        if (ps2 > 8) ps2 = 8;
        int rest = tq - 1 - ps2;  // PROP + PS1
        int ps1 = rest / 2;
        int prop = rest - ps1;
        if (ps1 > 8) { ps1 = 8; prop = rest - ps1; }
        if (prop > 8) { prop = 8; ps1 = rest - prop; }
        if (ps1 < 1 || prop < 1 || ps1 > 8 || prop + ps1 < ps2) continue;
        float sp = 100.0f * (float)(tq - ps2) / (float)tq;
        float err = fabsf(sp - sample_point_pct);
        if (!found || err < best_err - 0.01f) {
            found = true;
            best_err = err;
            out->cnf1 = (uint8_t)(((sjw_tq - 1) << 6) | brp);
            out->cnf2 = (uint8_t)(0x80 /* BTLMODE: PS2 from CNF3 */ | ((ps1 - 1) << 3) | (prop - 1));
            out->cnf3 = (uint8_t)(ps2 - 1);
            out->tq_per_bit = (uint8_t)tq;
            out->sample_point_pct = sp;
        }
    }
    return found;
}
