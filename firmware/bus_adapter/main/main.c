// FleetPulse bus adapter (ТЗ §6.14) — bring-up firmware.
// 1. Wiring self-test of the MCP2515 module: SPI (reset, CANSTAT, register
//    write/read-back), INT line, loopback frames (standard and extended).
// 2. Listen-only monitor of the bus: J1939 values decoded into VehicleData,
//    frame rate, error counters.
// 3. BLE peripheral: the module (S3) reads / subscribes to VehicleData.
// 4. Wi-Fi (home network, or its own setup access point) and a web page:
//    bus values, statistics, the last frames, network setup.
// Pins and CAN settings: config/bus_adapter.yaml; BLE contract:
// config/protocol.yaml ble.adapter (ba_config_gen.h).
#include <inttypes.h>
#include <stdio.h>
#include <string.h>

#include "ba_config_gen.h"
#include "ble.h"
#include "status.h"
#include "requests.h"
#include "twai_bus.h"
#include "web.h"
#include "wifi.h"
#include "driver/gpio.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "mcp2515.h"
#include "nvs_flash.h"

#define CFG(x) BA_CFG_BUS_ADAPTER_##x

static const char *TAG = "bus";
static int s_fail;

static void check(bool ok, const char *what, const char *hint) {
    if (ok) {
        printf("  PASS  %s\n", what);
    } else {
        printf("  FAIL  %s  -> %s\n", what, hint);
        s_fail++;
    }
}

static bool int_low(void) { return gpio_get_level(CFG(GPIO_MCP_INT)) == 0; }

static bool wait_int(uint32_t timeout_ms) {
    TickType_t start = xTaskGetTickCount();
    while (!int_low()) {
        if (xTaskGetTickCount() - start > pdMS_TO_TICKS(timeout_ms)) return false;
        vTaskDelay(1);
    }
    return true;
}

static void print_frame(const mcp2515_frame_t *f) {
    if (f->extended) {
        // J1939: priority 28..26, PGN 25..8, source address 7..0
        uint32_t pgn = (f->id >> 8) & 0x3FFFF;
        if (((pgn >> 8) & 0xFF) < 240) pgn &= 0x3FF00;  // PDU1: PS is the destination
        printf("  %08" PRIX32 "  pgn %6" PRIu32 " sa %02" PRIX32 "  [%u]", f->id, pgn, f->id & 0xFF, f->dlc);
    } else {
        printf("  %03" PRIX32 "                      [%u]", f->id, f->dlc);
    }
    for (int i = 0; i < f->dlc; i++) printf(" %02X", f->data[i]);
    printf("\n");
}

// One line of the decoded values; absent values as "-".
static void print_vehicle(void) {
    fleetpulse_v1_VehicleData v;
    status_vehicle(&v);
    if (!(v.has_engine_rpm || v.has_speed_kmh || v.has_coolant_c || v.has_fuel_rate_lph || v.has_engine_hours ||
          v.has_fuel_used_l || v.has_odometer_km || v.active_dtcs))
        return;
    char line[200];
    int n = snprintf(line, sizeof line, "[veh]");
#define VAL(has, val, fmt, name)                                                                     \
    n += snprintf(line + n, sizeof line - (size_t)n, has ? "  " name " " fmt : "  " name " -", val); \
    if (n >= (int)sizeof line) n = sizeof line - 1;
    VAL(v.has_engine_rpm, v.engine_rpm, "%.0f", "rpm")
    VAL(v.has_speed_kmh, v.speed_kmh, "%.1f km/h", "speed")
    VAL(v.has_coolant_c, v.coolant_c, "%.0f C", "coolant")
    VAL(v.has_fuel_rate_lph, v.fuel_rate_lph, "%.1f L/h", "fuel")
    VAL(v.has_engine_hours, v.engine_hours, "%.1f h", "hours")
    VAL(v.has_fuel_used_l, v.fuel_used_l, "%.0f L", "used")
    VAL(v.has_odometer_km, v.odometer_km, "%.1f km", "odo")
#undef VAL
    if (v.active_dtcs) n += snprintf(line + n, sizeof line - (size_t)n, "  DM1 %u codes, lamps %02X",
                                     (unsigned)v.active_dtcs, (unsigned)v.dm1_lamps);
    if (n >= (int)sizeof line) n = sizeof line - 1;
    printf("%s\n", line);
}

static void selftest(void) {
    printf("\n=== MCP2515 wiring self-test ===\n");
    printf("SCK GPIO%d  SI GPIO%d  SO GPIO%d  CS GPIO%d  INT GPIO%d  SPI %d Hz\n", CFG(GPIO_SPI_SCK),
           CFG(GPIO_SPI_MOSI), CFG(GPIO_SPI_MISO), CFG(GPIO_SPI_CS), CFG(GPIO_MCP_INT), CFG(SPI_CLOCK_HZ));

    uint8_t stat = 0;
    mcp2515_read(MCP2515_CANSTAT, &stat, 1);
    printf("  CANSTAT after reset = 0x%02X (expected 0x80)\n", stat);
    check((stat & 0xE0) == 0x80, "SPI read: chip in configuration mode after RESET",
          stat == 0xFF ? "SO reads 1s: SO/GPIO10 open, CS/GPIO7 or VCC missing"
          : stat == 0x00 ? "SO reads 0s: SCK/GPIO3 or CS/GPIO7 not reaching the chip, or no 3.3 V"
                         : "garbled: check SCK/SI/SO wiring and the common GND");

    bool rw = true;
    for (int i = 0; i < 2; i++) {
        uint8_t w = i ? 0xAA : 0x55, r = 0;
        mcp2515_write(MCP2515_CNF1, &w, 1);
        mcp2515_read(MCP2515_CNF1, &r, 1);
        printf("  CNF1 write 0x%02X read 0x%02X\n", w, r);
        rw = rw && r == w;
    }
    check(rw, "SPI write/read-back (SI line)", "SI/GPIO6 open or swapped with SO");

    mcp2515_timing_t t;
    bool timing = mcp2515_timing(CFG(CAN_CRYSTAL_HZ), CFG(CAN_BITRATE_BPS), CFG(CAN_SAMPLE_POINT_PCT),
                                 CFG(CAN_SJW_TQ), &t);
    check(timing, "bit timing for the crystal/bitrate pair", "change can.bitrate_bps or can.crystal_hz");
    if (!timing) return;
    printf("  %d kbit/s, crystal %d MHz: %u TQ, sample point %.1f%%  CNF1 %02X CNF2 %02X CNF3 %02X\n",
           CFG(CAN_BITRATE_BPS) / 1000, CFG(CAN_CRYSTAL_HZ) / 1000000, t.tq_per_bit, t.sample_point_pct,
           t.cnf1, t.cnf2, t.cnf3);
    mcp2515_set_timing(&t);
    mcp2515_accept_all();
    uint8_t clear = 0;
    mcp2515_write(MCP2515_CANINTF, &clear, 1);

    check(!int_low(), "INT idle high", "INT/GPIO5 shorted to GND, or wired to another pin");

    esp_err_t err = mcp2515_set_mode(MCP2515_MODE_LOOPBACK);
    check(err == ESP_OK, "loopback mode", "chip does not change mode: crystal not oscillating?");
    if (err != ESP_OK) return;

    int ok = 0, irq = 0;
    for (int i = 0; i < CFG(SELFTEST_LOOPBACK_FRAMES); i++) {
        mcp2515_frame_t tx = {.extended = i & 1, .dlc = 8};
        tx.id = tx.extended ? 0x18FEF100u + (uint32_t)i : 0x123u + (uint32_t)i;  // J1939 CCVS-like / 11-bit
        for (int k = 0; k < 8; k++) tx.data[k] = (uint8_t)(i * 16 + k);
        mcp2515_send(&tx);
        if (wait_int(CFG(SELFTEST_INT_TIMEOUT_MS))) irq++;
        mcp2515_frame_t rx;
        TickType_t start = xTaskGetTickCount();
        while (mcp2515_receive(&rx) == ESP_ERR_NOT_FOUND &&
               xTaskGetTickCount() - start < pdMS_TO_TICKS(CFG(SELFTEST_INT_TIMEOUT_MS))) {
            vTaskDelay(1);
        }
        bool same = rx.id == tx.id && rx.extended == tx.extended && rx.dlc == tx.dlc &&
                    memcmp(rx.data, tx.data, tx.dlc) == 0;
        if (same) ok++;
    }
    printf("  loopback: %d/%d frames back, INT fired %d/%d\n", ok, CFG(SELFTEST_LOOPBACK_FRAMES), irq,
           CFG(SELFTEST_LOOPBACK_FRAMES));
    check(ok == CFG(SELFTEST_LOOPBACK_FRAMES), "loopback frames (controller + SPI data path)",
          "frames lost: check the crystal and the SPI clock");
    check(irq == CFG(SELFTEST_LOOPBACK_FRAMES), "INT line goes low on receive",
          "INT/GPIO5 open (the driver can poll instead, slower)");
    check(!int_low(), "INT released after reading", "INT stuck low");
}

// Active bus test (config selftest.bus_tx_test, off by default): normal mode,
// where the controller ACKs other nodes' frames and must read its own bits
// back through the transceiver, then ONE frame in one-shot mode.
static void bus_tx_test(void) {
    printf("\n=== Bus TX test (normal mode, one frame 0x%08X) ===\n", (unsigned)CFG(SELFTEST_BUS_TX_TEST_FRAME_ID));
    mcp2515_modify(MCP2515_CANCTRL, MCP2515_CANCTRL_OSM, MCP2515_CANCTRL_OSM);
    if (mcp2515_set_mode(MCP2515_MODE_NORMAL) != ESP_OK) {
        printf("  FAIL  normal mode not entered\n");
        return;
    }
    uint32_t rx = 0;
    TickType_t start = xTaskGetTickCount();
    while (xTaskGetTickCount() - start < pdMS_TO_TICKS(CFG(SELFTEST_BUS_TX_TEST_NORMAL_LISTEN_MS))) {
        mcp2515_frame_t f;
        while (mcp2515_receive(&f) == ESP_OK) {
            if (rx < CFG(SELFTEST_FRAMES_SHOWN_PER_PERIOD)) print_frame(&f);
            rx++;
        }
        vTaskDelay(1);
    }
    uint8_t eflg, tec, rec;
    mcp2515_errors(&eflg, &tec, &rec);
    printf("  normal mode %d ms: %" PRIu32 " frames received, TEC %u REC %u EFLG %02X\n",
           CFG(SELFTEST_BUS_TX_TEST_NORMAL_LISTEN_MS), rx, tec, rec, eflg);

    mcp2515_frame_t tx = {.id = CFG(SELFTEST_BUS_TX_TEST_FRAME_ID), .extended = true, .dlc = 8,
                          .data = {'F', 'P', '-', 'T', 'E', 'S', 'T', 0}};
    mcp2515_send(&tx);
    uint8_t ctrl = 0;
    start = xTaskGetTickCount();
    do {
        vTaskDelay(1);
        mcp2515_read(MCP2515_TXB0CTRL, &ctrl, 1);
    } while ((ctrl & 0x08) && xTaskGetTickCount() - start < pdMS_TO_TICKS(CFG(SELFTEST_BUS_TX_TEST_TX_TIMEOUT_MS)));
    uint8_t sent_state = ctrl;
    if (ctrl & 0x08) {  // never started: abort, and wait until the buffer is released
        mcp2515_modify(MCP2515_CANCTRL, MCP2515_CANCTRL_ABAT, MCP2515_CANCTRL_ABAT);
        start = xTaskGetTickCount();
        do {
            vTaskDelay(1);
            mcp2515_read(MCP2515_TXB0CTRL, &ctrl, 1);
        } while ((ctrl & 0x08) && xTaskGetTickCount() - start < pdMS_TO_TICKS(CFG(SELFTEST_BUS_TX_TEST_TX_TIMEOUT_MS)));
    }
    mcp2515_errors(&eflg, &tec, &rec);
    printf("  test frame: TXB0CTRL %02X (%s%s%s%s)  TEC %u REC %u EFLG %02X\n", sent_state,
           (sent_state & 0x78) == 0 ? "sent and acknowledged" : "",
           sent_state & 0x08 ? "never started: RXCAN never saw an idle bus " : "",
           sent_state & 0x20 ? "arbitration lost " : "", sent_state & 0x10 ? "bus error " : "", tec, rec, eflg);
    ctrl = sent_state;
    mcp2515_modify(MCP2515_CANCTRL, MCP2515_CANCTRL_ABAT | MCP2515_CANCTRL_OSM, 0);
    printf("  verdict: %s\n", rx > 0 && (ctrl & 0x78) == 0
                                 ? "transceiver works both ways: the listen-only path is the problem"
                             : rx > 0 ? "receiving works in normal mode; transmit path faulty"
                             : (ctrl & 0x08) ? "RXCAN held dominant (0 V): transceiver RXD stuck low"
                             : (ctrl & 0x10) ? "own bits not read back: RXD -> RXCAN path faulty (transceiver)"
                                             : "nothing received, frame state unclear");
}

static void monitor(void) {
    esp_err_t err = mcp2515_set_mode(MCP2515_MODE_LISTEN_ONLY);
    printf("\n=== Listen-only monitor, %d kbit/s (%s) ===\n", CFG(CAN_BITRATE_BPS) / 1000,
           err == ESP_OK ? "never acknowledges or sends" : "MODE CHANGE FAILED");
    uint32_t total = 0, in_period = 0, shown = 0;
    TickType_t period_start = xTaskGetTickCount();
    for (;;) {
        mcp2515_frame_t f;
        while (mcp2515_receive(&f) == ESP_OK) {
            status_frame(&f);
            total++;
            in_period++;
            if (shown < CFG(SELFTEST_FRAMES_SHOWN_PER_PERIOD)) {
                print_frame(&f);
                shown++;
            }
        }
        TickType_t now = xTaskGetTickCount();
        if (now - period_start >= pdMS_TO_TICKS(CFG(SELFTEST_STATS_PERIOD_MS))) {
            uint8_t eflg = 0, tec = 0, rec = 0;
            mcp2515_errors(&eflg, &tec, &rec);
            float secs = (float)(now - period_start) * portTICK_PERIOD_MS / 1000.0f;
            mcp2515_diag_t diag = {0};
            mcp2515_diag(&diag);
            if (diag.opmode != MCP2515_MODE_LISTEN_ONLY) mcp2515_set_mode(MCP2515_MODE_LISTEN_ONLY);
            status_period((uint32_t)(in_period / secs + 0.5f), eflg, rec, &diag);
            printf("[bus] %.0f frames/s  total %" PRIu32 "  mode %s  EFLG %02X  REC %u  %s%s  module %s\n",
                   in_period / secs, total, diag.opmode == MCP2515_MODE_LISTEN_ONLY ? "listen-only" : "NOT listen-only",
                   eflg, rec, diag.message_error ? "MALFORMED FRAMES SEEN" : "no malformed frames",
                   diag.rx_overflow ? "  RX OVERFLOW" : "", ba_ble_linked() ? "linked" : "not linked");
            if (in_period == 0)
                printf("[bus] silent: %s\n", diag.message_error
                                                  ? "bits arrive but do not decode: bitrate, crystal or H/L swapped"
                                                  : "no edges on RXCAN: transceiver RXD stuck (VCC, VIO, Rs/STB, solder), H/L wiring, bus idle");
            print_vehicle();
            in_period = shown = 0;
            period_start = now;
        }
        if (!int_low()) vTaskDelay(1);
    }
}

// Backend twai: listen-only monitor of the built-in controller (the MCP2515
// self-test does not apply; the SN65HVD230 module needs no set-up).
static void twai_monitor(void) {
    esp_err_t err = twai_bus_start();
    status_selftest(err == ESP_OK, err == ESP_OK ? 0 : 1);
    status_listen_only(twai_bus_listen_only());
    printf("\n=== TWAI %s monitor, %d kbit/s, TX GPIO%d RX GPIO%d (%s) ===\n",
           twai_bus_listen_only() ? "listen-only" : "normal-mode", CFG(CAN_BITRATE_BPS) / 1000, CFG(GPIO_TWAI_TX),
           CFG(GPIO_TWAI_RX),
           err != ESP_OK              ? esp_err_to_name(err)
           : twai_bus_listen_only()   ? "never acknowledges or sends"
                                      : "ACKs frames; sends J1939 requests only");
    if (err != ESP_OK) return;
    requests_init(twai_bus_send, NULL, status_now_ms());
    TickType_t last_tick = xTaskGetTickCount();
    uint32_t total = 0, in_period = 0, shown = 0;
    twai_bus_status_t prev = {0};
    TickType_t period_start = xTaskGetTickCount();
    for (;;) {
        mcp2515_frame_t f;
        if (twai_bus_receive(&f, CFG(TWAI_RECEIVE_WAIT_MS))) {
            status_frame(&f);
            if (f.extended) requests_on_frame(f.id, f.data, f.dlc, status_now_ms());
            total++;
            in_period++;
            if (shown < CFG(SELFTEST_FRAMES_SHOWN_PER_PERIOD)) {
                print_frame(&f);
                shown++;
            }
        }
        TickType_t now = xTaskGetTickCount();
        if (now - last_tick >= pdMS_TO_TICKS(CFG(REQUESTS_TICK_MS))) {
            requests_tick(status_now_ms());
            last_tick = now;
        }
        if (now - period_start < pdMS_TO_TICKS(CFG(SELFTEST_STATS_PERIOD_MS))) continue;
        twai_bus_status_t st;
        twai_bus_status(&st);
        mcp2515_diag_t diag = {
            .opmode = st.running ? MCP2515_MODE_LISTEN_ONLY : 0,
            .message_error = st.bus_errors != prev.bus_errors,
            .rx_overflow = st.rx_missed != prev.rx_missed,
        };
        float secs = (float)(now - period_start) * portTICK_PERIOD_MS / 1000.0f;
        status_period((uint32_t)(in_period / secs + 0.5f), 0, (uint8_t)(st.rec > 255 ? 255 : st.rec), &diag);
        printf("[twai] %.0f frames/s  total %" PRIu32 "  %s  REC %" PRIu32 "  bus errors +%" PRIu32 "  lost +%" PRIu32
               "  module %s\n",
               in_period / secs, total, st.running ? "running" : "NOT RUNNING", st.rec, st.bus_errors - prev.bus_errors,
               st.rx_missed - prev.rx_missed, ba_ble_linked() ? "linked" : "not linked");
        print_vehicle();
        prev = st;
        in_period = shown = 0;
        period_start = now;
    }
}

static void mcp2515_backend(void) {
    status_listen_only(true);  // the MCP2515 backend only listens
    gpio_config_t io = {
        .pin_bit_mask = 1ULL << CFG(GPIO_MCP_INT),
        .mode = GPIO_MODE_INPUT,
        .pull_up_en = GPIO_PULLUP_ENABLE,  // INT is push-pull; the pull-up shows an open line as "high"
    };
    gpio_config(&io);
    mcp2515_bus_t bus = {
        .sck = CFG(GPIO_SPI_SCK),
        .mosi = CFG(GPIO_SPI_MOSI),
        .miso = CFG(GPIO_SPI_MISO),
        .cs = CFG(GPIO_SPI_CS),
        .clock_hz = CFG(SPI_CLOCK_HZ),
        .queue_len = CFG(SPI_QUEUE_LEN),
        .reset_wait_ms = CFG(MCP2515_RESET_WAIT_MS),
        .mode_timeout_ms = CFG(MCP2515_MODE_TIMEOUT_MS),
    };
    esp_err_t err = mcp2515_init(&bus);
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "SPI init: %s", esp_err_to_name(err));
        return;
    }
    selftest();
    printf("\nSELFTEST %s (%d failed)\n", s_fail ? "FAIL" : "PASS", s_fail);
    status_selftest(s_fail == 0, s_fail);
    if (CFG(SELFTEST_BUS_TX_TEST_ENABLED)) bus_tx_test();
    monitor();
}

void app_main(void) {
    status_init();
    // NVS: radio calibration, Wi-Fi network credentials.
    esp_err_t nvs = nvs_flash_init();
    if (nvs == ESP_ERR_NVS_NO_FREE_PAGES || nvs == ESP_ERR_NVS_NEW_VERSION_FOUND) {
        nvs_flash_erase();
        nvs_flash_init();
    }
    vTaskDelay(pdMS_TO_TICKS(1500));  // let the USB console attach
    esp_err_t err = ba_ble_start(status_vehicle);
    if (err != ESP_OK) ESP_LOGE(TAG, "BLE: %s", esp_err_to_name(err));
    err = ba_wifi_start();
    if (err != ESP_OK) ESP_LOGE(TAG, "Wi-Fi: %s", esp_err_to_name(err));
    err = ba_web_start();
    if (err != ESP_OK) ESP_LOGE(TAG, "web: %s", esp_err_to_name(err));
    if (strcmp(CFG(CAN_BACKEND), "twai") == 0) {
        twai_monitor();
    } else {
        mcp2515_backend();
    }
}
