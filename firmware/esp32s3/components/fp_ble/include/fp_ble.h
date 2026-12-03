/*
 * fp_ble — BLE GATT peripheral (NimBLE), spec §6.11: advertising, the
 * FleetPulse service, streaming of fp_outbox to the phone (events by
 * indication first, then summaries by notification; the same path replays
 * after a reconnect and carries live records). UUIDs, timings, MTU:
 * config/protocol.yaml. The transport knows nothing about commands' meaning:
 * they go to the application through on_command.
 *
 * The module is also the BLE central of the bus adapter (spec §6.14): it finds
 * the adapter by its service UUID and keeps its latest VehicleData.
 */
#pragma once

#include "esp_err.h"
#include "fleetpulse/v1/fleetpulse.pb.h"

typedef enum {
    FP_BLE_STATE_ADVERTISING = 0,
    FP_BLE_STATE_CONNECTED,
} fp_ble_state_t;

typedef struct {
    /* Connection state changes (NimBLE host or timer task). */
    void (*on_state)(fp_ble_state_t state, void *ctx);
    /* Fill DeviceInfo for a read (NimBLE host task; keep it short). */
    void (*device_info)(fleetpulse_v1_DeviceInfo *out, void *ctx);
    /* Execute a decoded command and fill its result (NimBLE host task). */
    void (*on_command)(const fleetpulse_v1_Command *cmd, fleetpulse_v1_CommandResult *result, void *ctx);
    void *ctx;
} fp_ble_callbacks_t;

/* Start NimBLE, the service and the stream task. After nvs_flash_init(). */
esp_err_t fp_ble_start(const fp_ble_callbacks_t *callbacks);

/* The outbox has new records or ACKs: wake the stream task (any task). */
void fp_ble_outbox_changed(void);

/* The adapter's latest VehicleData if linked and fresh (any task). */
bool fp_ble_adapter_vehicle(fleetpulse_v1_VehicleData *out);
bool fp_ble_adapter_linked(void);
/* Sends the bus protocol to the adapter (AdapterControl); ESP_ERR_INVALID_STATE
 * when no adapter is linked. NimBLE host task (command handler). */
esp_err_t fp_ble_adapter_set_bus(fleetpulse_v1_VehicleBus bus);

/* The phone gateway is connected and takes the summary stream (any task). */
bool fp_ble_phone_linked(void);
