/*
 * fp_ble — BLE GATT peripheral (NimBLE). UUIDs, advertising and connection
 * parameters: config/protocol.yaml.
 */
#pragma once

#include "esp_err.h"

typedef enum {
    FP_BLE_STATE_ADVERTISING = 0,
    FP_BLE_STATE_CONNECTED,
} fp_ble_state_t;

/* Called from the NimBLE host task or the esp_timer task: keep it short. */
typedef void (*fp_ble_state_cb_t)(fp_ble_state_t state, void *ctx);

/* Start the NimBLE host and advertising. Call once, after nvs_flash_init(). */
esp_err_t fp_ble_start(fp_ble_state_cb_t on_state, void *ctx);
