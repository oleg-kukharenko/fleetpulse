#pragma once

#include <stdbool.h>

#include "esp_err.h"
#include "fleetpulse/v1/fleetpulse.pb.h"

// Fills the current VehicleData (called from the BLE host and a timer task).
typedef void (*ba_ble_snapshot_fn)(fleetpulse_v1_VehicleData *out);

// Starts NimBLE: advertising, the adapter service, periodic notifications.
esp_err_t ba_ble_start(ba_ble_snapshot_fn snapshot);
bool ba_ble_linked(void);
// Advertised name, e.g. FP-Bus-DBA2 (valid after ba_ble_start).
const char *ba_ble_name(void);
