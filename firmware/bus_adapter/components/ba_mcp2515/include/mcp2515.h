// MCP2515 stand-alone CAN controller over SPI (ESP-IDF spi_master).
// Minimal driver for the bus adapter: reset, bit timing, modes, one TX
// buffer, both RX buffers, interrupt flags. Not thread-safe: one task owns it.
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    MCP2515_MODE_NORMAL = 0x00,
    MCP2515_MODE_SLEEP = 0x20,
    MCP2515_MODE_LOOPBACK = 0x40,
    MCP2515_MODE_LISTEN_ONLY = 0x60,
    MCP2515_MODE_CONFIG = 0x80,
} mcp2515_mode_t;

typedef struct {
    uint32_t id;       // 11- or 29-bit identifier
    bool extended;     // 29-bit (J1939)
    bool rtr;
    uint8_t dlc;       // 0..8
    uint8_t data[8];
} mcp2515_frame_t;

typedef struct {
    int sck, mosi, miso, cs;  // GPIOs
    int clock_hz;
    int queue_len;
    uint32_t reset_wait_ms;
    uint32_t mode_timeout_ms;
} mcp2515_bus_t;

// Bit timing registers for one crystal/bitrate pair.
typedef struct {
    uint8_t cnf1, cnf2, cnf3;
    uint8_t tq_per_bit;
    float sample_point_pct;  // achieved
} mcp2515_timing_t;

// Pure: chooses BRP and segments (SYNC + PROP + PS1 + PS2, 8..25 TQ) closest
// to the wanted sample point. Returns false when the pair has no exact solution.
bool mcp2515_timing(uint32_t crystal_hz, uint32_t bitrate_bps, float sample_point_pct,
                    uint8_t sjw_tq, mcp2515_timing_t *out);

esp_err_t mcp2515_init(const mcp2515_bus_t *bus);
// RESET instruction; afterwards the chip is in configuration mode.
esp_err_t mcp2515_reset(void);
esp_err_t mcp2515_read(uint8_t reg, uint8_t *buf, int n);
esp_err_t mcp2515_write(uint8_t reg, const uint8_t *buf, int n);
esp_err_t mcp2515_modify(uint8_t reg, uint8_t mask, uint8_t value);
// CNF1..3 (configuration mode only).
esp_err_t mcp2515_set_timing(const mcp2515_timing_t *t);
// Requests the mode and waits until CANSTAT.OPMOD reports it.
esp_err_t mcp2515_set_mode(mcp2515_mode_t mode);
// Accept every frame into RXB0 (rollover to RXB1); enable RX interrupts.
esp_err_t mcp2515_accept_all(void);
esp_err_t mcp2515_send(const mcp2515_frame_t *f);
// One received frame if any (clears its RXnIF); ESP_ERR_NOT_FOUND when empty.
esp_err_t mcp2515_receive(mcp2515_frame_t *f);
esp_err_t mcp2515_errors(uint8_t *eflg, uint8_t *tec, uint8_t *rec);

// Reception diagnostics since the previous call (sticky flags are cleared):
// MERRF is set even in listen-only mode when the controller sees a malformed
// frame on RXCAN — bits arrive but do not decode (bitrate, H/L, transceiver).
typedef struct {
    uint8_t opmode;      // CANSTAT.OPMOD (0x60 = listen-only)
    bool message_error;  // CANINTF.MERRF
    bool rx_overflow;    // EFLG.RX0OVR / RX1OVR: frames lost, the reader is too slow
} mcp2515_diag_t;
esp_err_t mcp2515_diag(mcp2515_diag_t *out);

// Registers used by callers.
#define MCP2515_CANSTAT 0x0E
#define MCP2515_CANCTRL 0x0F
#define MCP2515_CNF3 0x28
#define MCP2515_CNF2 0x29
#define MCP2515_CNF1 0x2A
#define MCP2515_CANINTE 0x2B
#define MCP2515_CANINTF 0x2C
#define MCP2515_TXB0CTRL 0x30  // ABTF 0x40, MLOA 0x20, TXERR 0x10, TXREQ 0x08
#define MCP2515_CANCTRL_OSM 0x08   // one-shot: a frame is sent once, never retried
#define MCP2515_CANCTRL_ABAT 0x10

#ifdef __cplusplus
}
#endif
