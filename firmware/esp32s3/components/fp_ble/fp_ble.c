#include "fp_ble.h"

#include "ble_internal.h"

#include <inttypes.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>

#include "esp_check.h"
#include "esp_log.h"
#include "esp_mac.h"
#include "esp_timer.h"
#include "host/ble_hs.h"
#include "host/util/util.h"
#include "nimble/nimble_port.h"
#include "nimble/nimble_port_freertos.h"
#include "services/gap/ble_svc_gap.h"
#include "services/gatt/ble_svc_gatt.h"

#include "fp_config_gen.h"

static const char *TAG = "fp_ble";

static const ble_uuid128_t SERVICE_UUID = BLE_UUID128_INIT(FP_CFG_PROTOCOL_BLE_UUIDS_SERVICE_BYTES_LE);

/* Device name: prefix + the last two MAC bytes in hex (spec §6.11). */
static char s_name[sizeof(FP_CFG_PROTOCOL_BLE_DEVICE_NAME_PREFIX) + 4];
static uint8_t s_own_addr_type;
static esp_timer_handle_t s_slow_timer;

ble_link_t g_link = {.conn = BLE_HS_CONN_HANDLE_NONE, .mtu = BLE_ATT_MTU_DFLT};
fp_ble_callbacks_t g_cb;

static int gap_event(struct ble_gap_event *event, void *arg);

static void report(fp_ble_state_t state)
{
    if (g_cb.on_state) {
        g_cb.on_state(state, g_cb.ctx);
    }
}

static void advertise(bool fast)
{
    if (ble_gap_adv_active()) {
        ble_gap_adv_stop();
    }

    struct ble_hs_adv_fields adv = {
        .flags = BLE_HS_ADV_F_DISC_GEN | BLE_HS_ADV_F_BREDR_UNSUP,
        .uuids128 = &SERVICE_UUID,
        .num_uuids128 = 1,
        .uuids128_is_complete = 1,
    };
    int rc = ble_gap_adv_set_fields(&adv);
    if (rc != 0) {
        ESP_LOGE(TAG, "advertising data: rc=%d", rc);
        return;
    }
    struct ble_hs_adv_fields rsp = {
        .name = (uint8_t *)s_name,
        .name_len = (uint8_t)strlen(s_name),
        .name_is_complete = 1,
    };
    rc = ble_gap_adv_rsp_set_fields(&rsp);
    if (rc != 0) {
        ESP_LOGE(TAG, "scan response: rc=%d", rc);
        return;
    }

    uint32_t interval_ms =
        fast ? FP_CFG_PROTOCOL_BLE_ADVERTISING_FAST_INTERVAL_MS : FP_CFG_PROTOCOL_BLE_ADVERTISING_SLOW_INTERVAL_MS;
    struct ble_gap_adv_params params = {
        .conn_mode = BLE_GAP_CONN_MODE_UND,
        .disc_mode = BLE_GAP_DISC_MODE_GEN,
        .itvl_min = BLE_GAP_ADV_ITVL_MS(interval_ms),
        .itvl_max = BLE_GAP_ADV_ITVL_MS(interval_ms),
    };
    rc = ble_gap_adv_start(s_own_addr_type, NULL, BLE_HS_FOREVER, &params, gap_event, NULL);
    if (rc != 0) {
        ESP_LOGE(TAG, "advertising start: rc=%d", rc);
        return;
    }
    if (fast) {
        esp_timer_stop(s_slow_timer);
        esp_timer_start_once(s_slow_timer, (uint64_t)FP_CFG_PROTOCOL_BLE_ADVERTISING_FAST_DURATION_MS * 1000);
    }
    ESP_LOGI(TAG, "advertising as %s every %" PRIu32 " ms", s_name, interval_ms);
    report(FP_BLE_STATE_ADVERTISING);
}

static void slow_down(void *arg)
{
    (void)arg;
    if (ble_gap_adv_active()) {
        advertise(false);
    }
}

static void request_connection_params(uint16_t conn)
{
    struct ble_gap_upd_params params = {
        .itvl_min = BLE_GAP_CONN_ITVL_MS(FP_CFG_PROTOCOL_BLE_CONNECTION_INTERVAL_MIN_MS),
        .itvl_max = BLE_GAP_CONN_ITVL_MS(FP_CFG_PROTOCOL_BLE_CONNECTION_INTERVAL_MAX_MS),
        .latency = FP_CFG_PROTOCOL_BLE_CONNECTION_LATENCY,
        .supervision_timeout = FP_CFG_PROTOCOL_BLE_CONNECTION_SUPERVISION_TIMEOUT_MS / 10, /* 10 ms units */
    };
    int rc = ble_gap_update_params(conn, &params);
    if (rc != 0) {
        ESP_LOGW(TAG, "connection parameters request: rc=%d", rc);
    }
}

static int gap_event(struct ble_gap_event *event, void *arg)
{
    (void)arg;
    switch (event->type) {
    case BLE_GAP_EVENT_CONNECT:
        if (event->connect.status != 0) {
            ESP_LOGW(TAG, "connection failed: status=%d", event->connect.status);
            advertise(true);
            return 0;
        }
        esp_timer_stop(s_slow_timer);
        ESP_LOGI(TAG, "connected: handle=%d", event->connect.conn_handle);
        g_link.conn = event->connect.conn_handle;
        g_link.mtu = BLE_ATT_MTU_DFLT;
        g_link.sub_events = g_link.sub_summaries = g_link.sub_status = false;
        report(FP_BLE_STATE_CONNECTED);
        stream_on_connect();
        int rc = ble_gattc_exchange_mtu(event->connect.conn_handle, NULL, NULL);
        if (rc != 0) {
            ESP_LOGW(TAG, "MTU exchange: rc=%d", rc);
        }
        request_connection_params(event->connect.conn_handle);
        return 0;

    case BLE_GAP_EVENT_DISCONNECT:
        ESP_LOGI(TAG, "disconnected: reason=0x%x", event->disconnect.reason);
        g_link.conn = BLE_HS_CONN_HANDLE_NONE;
        g_link.sub_events = g_link.sub_summaries = g_link.sub_status = false;
        stream_on_disconnect();
        advertise(true);
        return 0;

    case BLE_GAP_EVENT_MTU:
        g_link.mtu = event->mtu.value;
        if (event->mtu.value < FP_CFG_PROTOCOL_BLE_MTU_MIN) {
            ESP_LOGW(TAG, "MTU %d < %d: payloads will be fragmented", event->mtu.value, FP_CFG_PROTOCOL_BLE_MTU_MIN);
        } else {
            ESP_LOGI(TAG, "MTU %d", event->mtu.value);
        }
        return 0;

    case BLE_GAP_EVENT_CONN_UPDATE: {
        struct ble_gap_conn_desc desc;
        if (ble_gap_conn_find(event->conn_update.conn_handle, &desc) == 0) {
            ESP_LOGI(TAG, "connection: interval %d.%02d ms, latency %d, timeout %d ms", desc.conn_itvl * 125 / 100,
                     desc.conn_itvl * 125 % 100, desc.conn_latency, desc.supervision_timeout * 10);
        }
        return 0;
    }

    case BLE_GAP_EVENT_SUBSCRIBE: {
        uint16_t h = event->subscribe.attr_handle;
        if (h == g_h_events) {
            g_link.sub_events = event->subscribe.cur_indicate;
        } else if (h == g_h_summary) {
            g_link.sub_summaries = event->subscribe.cur_notify;
        } else if (h == g_h_status) {
            g_link.sub_status = event->subscribe.cur_notify;
        }
        ESP_LOGI(TAG, "subscriptions: events %d, summaries %d, status %d", g_link.sub_events,
                 g_link.sub_summaries, g_link.sub_status);
        stream_on_subscribe();
        return 0;
    }

    case BLE_GAP_EVENT_NOTIFY_TX:
        if (event->notify_tx.indication && event->notify_tx.status != 0) {
            /* BLE_HS_EDONE: confirmed; anything else: failed or timed out */
            stream_on_indicate_done(event->notify_tx.status == BLE_HS_EDONE);
        }
        return 0;

    case BLE_GAP_EVENT_ADV_COMPLETE:
        advertise(true);
        return 0;

    default:
        return 0;
    }
}

static void on_sync(void)
{
    int rc = ble_hs_util_ensure_addr(0);
    if (rc == 0) {
        rc = ble_hs_id_infer_auto(0, &s_own_addr_type);
    }
    if (rc != 0) {
        ESP_LOGE(TAG, "BLE address: rc=%d", rc);
        return;
    }
    advertise(true);
    adapter_start(s_own_addr_type);
}

static void on_reset(int reason)
{
    ESP_LOGE(TAG, "host reset: reason=%d", reason);
}

static void host_task(void *arg)
{
    (void)arg;
    nimble_port_run();
    nimble_port_freertos_deinit();
}

esp_err_t fp_ble_start(const fp_ble_callbacks_t *callbacks)
{
    g_cb = *callbacks;

    uint8_t mac[6];
    ESP_RETURN_ON_ERROR(esp_read_mac(mac, ESP_MAC_BT), TAG, "read MAC");
    snprintf(s_name, sizeof s_name, "%s%02X%02X", FP_CFG_PROTOCOL_BLE_DEVICE_NAME_PREFIX, mac[4], mac[5]);

    const esp_timer_create_args_t timer = {.callback = slow_down, .name = "ble_adv_slow"};
    ESP_RETURN_ON_ERROR(esp_timer_create(&timer, &s_slow_timer), TAG, "timer");

    ESP_RETURN_ON_ERROR(nimble_port_init(), TAG, "NimBLE init");
    ble_hs_cfg.sync_cb = on_sync;
    ble_hs_cfg.reset_cb = on_reset;
    ble_svc_gap_init();
    ESP_RETURN_ON_ERROR(gatt_init(), TAG, "GATT");
    ESP_RETURN_ON_FALSE(ble_svc_gap_device_name_set(s_name) == 0, ESP_FAIL, TAG, "device name");
    ESP_RETURN_ON_ERROR(stream_start(), TAG, "stream task");

    nimble_port_freertos_init(host_task);
    return ESP_OK;
}

bool fp_ble_phone_linked(void)
{
    return g_link.conn != BLE_HS_CONN_HANDLE_NONE && g_link.sub_summaries;
}
