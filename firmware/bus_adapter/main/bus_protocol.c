#include "bus_protocol.h"

#include <stdio.h>
#include <string.h>

#include "ba_config_gen.h"
#include "esp_system.h"
#include "esp_timer.h"
#include "nvs.h"

#define CFG(x) BA_CFG_BUS_ADAPTER_##x
#define NVS_NS "ba_bus"
#define NVS_KEY "protocol"

static fleetpulse_v1_VehicleBus s_bus;
static esp_timer_handle_t s_restart;

static fleetpulse_v1_VehicleBus from_config(void) {
    return strcmp(CFG(CAN_PROTOCOL), "j1939") == 0 ? fleetpulse_v1_VehicleBus_J1939 : fleetpulse_v1_VehicleBus_OBD2;
}

static bool valid(fleetpulse_v1_VehicleBus bus) {
    return bus == fleetpulse_v1_VehicleBus_J1939 || bus == fleetpulse_v1_VehicleBus_OBD2;
}

void bus_protocol_load(void) {
    s_bus = from_config();
    nvs_handle_t h;
    if (nvs_open(NVS_NS, NVS_READONLY, &h) == ESP_OK) {
        uint8_t v;
        if (nvs_get_u8(h, NVS_KEY, &v) == ESP_OK && valid((fleetpulse_v1_VehicleBus)v)) s_bus = (fleetpulse_v1_VehicleBus)v;
        nvs_close(h);
    }
}

fleetpulse_v1_VehicleBus bus_protocol(void) { return s_bus; }

uint32_t bus_protocol_bitrate(void) {
    return s_bus == fleetpulse_v1_VehicleBus_J1939 ? CFG(J1939_BITRATE_BPS) : CFG(OBD2_BITRATE_BPS);
}

const char *bus_protocol_name(fleetpulse_v1_VehicleBus bus) {
    return bus == fleetpulse_v1_VehicleBus_J1939 ? "J1939" : bus == fleetpulse_v1_VehicleBus_OBD2 ? "OBD-II" : "?";
}

static void restart(void *arg) {
    (void)arg;
    esp_restart();
}

esp_err_t bus_protocol_set(fleetpulse_v1_VehicleBus bus) {
    if (!valid(bus)) return ESP_ERR_INVALID_ARG;
    if (bus == s_bus) return ESP_OK;
    nvs_handle_t h;
    esp_err_t err = nvs_open(NVS_NS, NVS_READWRITE, &h);
    if (err != ESP_OK) return err;
    err = nvs_set_u8(h, NVS_KEY, (uint8_t)bus);
    if (err == ESP_OK) err = nvs_commit(h);
    nvs_close(h);
    if (err != ESP_OK) return err;
    printf("[bus] protocol %s -> %s: restarting\n", bus_protocol_name(s_bus), bus_protocol_name(bus));
    if (s_restart == NULL) {
        const esp_timer_create_args_t t = {.callback = restart, .name = "proto_restart"};
        err = esp_timer_create(&t, &s_restart);
        if (err != ESP_OK) return err;
    }
    return esp_timer_start_once(s_restart, (uint64_t)CFG(CAN_RESTART_DELAY_MS) * 1000);
}
