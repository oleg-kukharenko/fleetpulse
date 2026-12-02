/* Shared state of the fp_ble parts (gap, gatt, stream). Internal. */
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "fp_ble.h"
#include "host/ble_hs.h"

typedef struct {
    uint16_t conn;            /* BLE_HS_CONN_HANDLE_NONE when disconnected */
    uint16_t mtu;
    volatile bool sub_events, sub_summaries, sub_status;
} ble_link_t;

extern ble_link_t g_link;
extern fp_ble_callbacks_t g_cb;
extern uint16_t g_h_summary, g_h_events, g_h_status; /* value handles */

esp_err_t gatt_init(void);
/* GAP events that the stream task needs. */
void stream_on_connect(void);
void stream_on_disconnect(void);
void stream_on_subscribe(void);
void stream_on_indicate_done(bool ok);
esp_err_t stream_start(void);

/* Bus adapter link, module = central (adapter.c). */
void adapter_start(uint8_t own_addr_type);
