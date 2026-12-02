// Backend "twai": the C3's built-in CAN controller + a 3.3 V transceiver
// module (SN65HVD230) on gpio.twai_tx / gpio.twai_rx. Listen-only, or
// normal mode while J1939 requests are enabled (config requests.enabled).
#include "twai_bus.h"

#include <string.h>

#include "ba_config_gen.h"
#include "bus_protocol.h"
#include "driver/twai.h"
#include "esp_check.h"

#define CFG(x) BA_CFG_BUS_ADAPTER_##x
#define TQ_PER_BIT 16  // quanta resolution = bitrate x 16: 125k..1M divide the 80 MHz source

static const char *TAG = "twai";

esp_err_t twai_bus_start(void) {
    twai_general_config_t g = TWAI_GENERAL_CONFIG_DEFAULT(CFG(GPIO_TWAI_TX), CFG(GPIO_TWAI_RX),
                                                          twai_bus_listen_only() ? TWAI_MODE_LISTEN_ONLY : TWAI_MODE_NORMAL);
    g.rx_queue_len = CFG(TWAI_RX_QUEUE_LEN);
    int tseg2 = (int)(TQ_PER_BIT * (100.0f - CFG(CAN_SAMPLE_POINT_PCT)) / 100.0f + 0.5f);
    if (tseg2 < 2) tseg2 = 2;
    twai_timing_config_t t = {
        .clk_src = TWAI_CLK_SRC_DEFAULT,
        .quanta_resolution_hz = bus_protocol_bitrate() * TQ_PER_BIT,
        .brp = 0,
        .tseg_1 = (uint8_t)(TQ_PER_BIT - 1 - tseg2),
        .tseg_2 = (uint8_t)tseg2,
        .sjw = CFG(CAN_SJW_TQ),
        .triple_sampling = false,
    };
    twai_filter_config_t f = TWAI_FILTER_CONFIG_ACCEPT_ALL();
    ESP_RETURN_ON_ERROR(twai_driver_install(&g, &t, &f), TAG, "install");
    return twai_start();
}

bool twai_bus_receive(ba_frame_t *out, uint32_t wait_ms) {
    twai_message_t m;
    if (twai_receive(&m, pdMS_TO_TICKS(wait_ms)) != ESP_OK) return false;
    memset(out, 0, sizeof *out);
    out->id = m.identifier;
    out->extended = m.extd;
    out->rtr = m.rtr;
    out->dlc = m.data_length_code > 8 ? 8 : m.data_length_code;
    memcpy(out->data, m.data, out->dlc);
    return true;
}

void twai_bus_status(twai_bus_status_t *out) {
    twai_status_info_t s = {0};
    twai_get_status_info(&s);
    out->rec = s.rx_error_counter;
    out->bus_errors = s.bus_error_count;
    out->rx_missed = s.rx_missed_count + s.rx_overrun_count;
    out->running = s.state == TWAI_STATE_RUNNING;
}

// OBD-II is request / response only; J1939 transmits only when requests are enabled.
bool twai_bus_listen_only(void) {
    return bus_protocol() == fleetpulse_v1_VehicleBus_J1939 && !BA_CFG_BUS_ADAPTER_REQUESTS_ENABLED;
}

int twai_bus_send(void *arg, uint32_t can_id, const uint8_t *data, uint8_t len) {
    (void)arg;
    if (twai_bus_listen_only() || len > 8) return -1;
    twai_message_t m = {.identifier = can_id, .extd = 1, .data_length_code = len};
    memcpy(m.data, data, len);
    return twai_transmit(&m, pdMS_TO_TICKS(CFG(REQUESTS_TICK_MS))) == ESP_OK ? 0 : -1;
}

int twai_bus_send_std(void *arg, uint32_t id, const uint8_t data[8]) {
    (void)arg;
    if (twai_bus_listen_only()) return -1;
    twai_message_t m = {.identifier = id, .extd = 0, .data_length_code = 8};
    memcpy(m.data, data, 8);
    return twai_transmit(&m, pdMS_TO_TICKS(CFG(OBD2_RESPONSE_TIMEOUT_MS))) == ESP_OK ? 0 : -1;
}
