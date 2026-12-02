// J1939 requests (PGN 59904) of the adapter: the whitelisted PGNs of
// config/bus_adapter.yaml, one at a time, each at most once per interval,
// through ba_j1939req (single frame, BAM, RTS/CTS, NACK, time-outs). Answers
// go to the decoder (engine hours) and the shared status (VIN, IDs, DM2).
#include "requests.h"

#include <inttypes.h>
#include <stdio.h>
#include <string.h>

#include "ba_config_gen.h"
#include "ba_vehicle.h"
#include "j1939req.h"
#include "status.h"

#define CFG(x) BA_CFG_BUS_ADAPTER_REQUESTS_##x
#define NS_PER_MS 1000000ull

#define PGN_HOURS 65253u
#define PGN_VIN 65260u
#define PGN_COMPONENT_ID 65259u
#define PGN_SOFTWARE_ID 65242u
#define PGN_DM2 65227u

static const uint32_t PGNS[] = CFG(PGNS);
static req_ctx s_req;
static int s_next;          // round robin over PGNS
static int s_current = -1;  // slot of the request in progress
static uint64_t s_start_after_ns;

// Printable ASCII up to the J1939 field delimiter '*', at most cap-1 chars.
static void ascii(const uint8_t *p, size_t len, char *out, size_t cap) {
    size_t n = 0;
    for (size_t i = 0; i < len && n + 1 < cap; i++) {
        if (p[i] == '*') {
            if (n > 0) out[n++] = ' ';  // fields of CI / SOFT: make|model|serial|unit
            continue;
        }
        if (p[i] >= 0x20 && p[i] < 0x7F) out[n++] = (char)p[i];
    }
    while (n > 0 && out[n - 1] == ' ') n--;
    out[n] = 0;
}

static void answered(int slot, const uint8_t *p, size_t len, uint8_t src, int64_t now_ms) {
    uint32_t pgn = PGNS[slot];
    char text[48] = {0};
    switch (pgn) {
    case PGN_HOURS: {
        // feed the decoder exactly as a broadcast HOURS frame would arrive
        uint8_t d[8];
        memset(d, 0xFF, sizeof d);
        memcpy(d, p, len < 8 ? len : 8);
        status_decode(req_make_id(6, pgn, REQ_GLOBAL, src), d, 8);
        uint32_t raw = (uint32_t)d[0] | (uint32_t)d[1] << 8 | (uint32_t)d[2] << 16 | (uint32_t)d[3] << 24;
        snprintf(text, sizeof text, raw <= 0xFAFFFFFFu ? "%.2f h" : "not available", raw * 0.05);
        break;
    }
    case PGN_VIN:
        ascii(p, len, text, sizeof text);
        if (text[0]) status_vin(text);
        break;
    case PGN_COMPONENT_ID:
    case PGN_SOFTWARE_ID:
        ascii(p, len, text, sizeof text);
        break;
    case PGN_DM2:  // 2 lamp bytes, then 4 bytes per code; SPN 0 is "no codes"
        snprintf(text, sizeof text, "%u previously active code(s)",
                 len >= 6 && !(p[2] == 0 && p[3] == 0 && p[4] == 0) ? (unsigned)((len - 2) / 4) : 0u);
        break;
    default:
        snprintf(text, sizeof text, "%u bytes", (unsigned)len);
        break;
    }
    (void)now_ms;
    printf("[req] PGN %" PRIu32 " from %02X: %s\n", pgn, src, text);
    status_request(slot, pgn, "OK", text);
}

void requests_init(requests_send_fn send, void *arg, int64_t now_ms) {
    req_config cfg;
    req_config_default(&cfg);
    cfg.tx_enabled = CFG(ENABLED);
    cfg.sa = CFG(SOURCE_ADDRESS);
    cfg.whitelist_len = 0;
    for (size_t i = 0; i < sizeof PGNS / sizeof PGNS[0] && i < REQ_MAX_WHITELIST; i++) {
        cfg.whitelist[cfg.whitelist_len++] = PGNS[i];
        status_request((int)i, PGNS[i], NULL, NULL);
    }
    cfg.min_interval_ns = (uint64_t)CFG(MIN_INTERVAL_MS) * NS_PER_MS;
    req_init(&s_req, &cfg, send, arg);
    s_start_after_ns = (uint64_t)(now_ms + CFG(FIRST_DELAY_MS)) * NS_PER_MS;
}

void requests_on_frame(uint32_t id, const uint8_t *data, uint8_t len, int64_t now_ms) {
    req_on_frame(&s_req, id, data, len, (uint64_t)now_ms * NS_PER_MS);
}

void requests_tick(int64_t now_ms) {
    if (!CFG(ENABLED)) return;
    uint64_t now = (uint64_t)now_ms * NS_PER_MS;
    req_on_tick(&s_req, now);
    const uint8_t *payload;
    size_t len;
    req_result r = req_take_result(&s_req, &payload, &len);
    if (s_current >= 0 && r != REQ_PENDING && r != REQ_IDLE) {
        if (r == REQ_OK) {
            answered(s_current, payload, len, s_req.src, now_ms);
        } else {
            printf("[req] PGN %" PRIu32 ": %s\n", PGNS[s_current], req_result_name(r));
            status_request(s_current, PGNS[s_current], req_result_name(r), "");
        }
        s_current = -1;
    }
    if (s_current >= 0 || now < s_start_after_ns) return;
    // next PGN whose interval has passed; the library refuses (nothing sent) otherwise
    for (size_t k = 0; k < sizeof PGNS / sizeof PGNS[0]; k++) {
        int slot = (s_next + (int)k) % (int)(sizeof PGNS / sizeof PGNS[0]);
        int rc = req_start(&s_req, PGNS[slot], CFG(DESTINATION_ADDRESS), now);
        if (rc == REQ_PENDING) {
            s_current = slot;
            s_next = slot + 1;
            return;
        }
        if (rc != REQ_ERR_TOO_SOON) {
            status_request(slot, PGNS[slot], req_result_name((req_result)rc), "");
        }
    }
}
