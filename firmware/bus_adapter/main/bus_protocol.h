// The vehicle bus protocol of the adapter: OBD-II (J1962, the default of
// config/bus_adapter.yaml can.protocol) or J1939. The choice made from the
// app (AdapterControl over BLE) or the web page is kept in NVS; a change
// restarts the adapter so the CAN controller comes up with the new bit rate.
#pragma once

#include <stdint.h>

#include "esp_err.h"
#include "fleetpulse/v1/fleetpulse.pb.h"

// Reads NVS (falls back to the configured default). Call once after nvs_flash_init.
void bus_protocol_load(void);
fleetpulse_v1_VehicleBus bus_protocol(void);
uint32_t bus_protocol_bitrate(void);
const char *bus_protocol_name(fleetpulse_v1_VehicleBus bus);
// Stores the protocol and restarts after can.restart_delay_ms when it changed.
esp_err_t bus_protocol_set(fleetpulse_v1_VehicleBus bus);
