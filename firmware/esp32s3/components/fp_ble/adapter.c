/* Bus adapter link (spec §6.14): the module is the BLE central of the adapter
 * (ESP32-C3) while it stays the peripheral of the phone. Scans for the adapter
 * service UUID, connects, subscribes to VehicleData and keeps the latest value
 * for the summary. Contract: config/protocol.yaml ble.adapter; search
 * settings: config/device.yaml adapter. */
#include <inttypes.h>
#include <string.h>

#include "ble_internal.h"
#include "esp_log.h"
#include "esp_timer.h"
#include "fp_config_gen.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "pb_decode.h"
#include "pb_encode.h"

static const char *TAG = "fp_adapter";

static const ble_uuid128_t UUID_SERVICE = BLE_UUID128_INIT(FP_CFG_PROTOCOL_BLE_ADAPTER_UUIDS_SERVICE_BYTES_LE);
static const ble_uuid128_t UUID_VEHICLE = BLE_UUID128_INIT(FP_CFG_PROTOCOL_BLE_ADAPTER_UUIDS_VEHICLE_DATA_BYTES_LE);
static const ble_uuid128_t UUID_CONTROL = BLE_UUID128_INIT(FP_CFG_PROTOCOL_BLE_ADAPTER_UUIDS_CONTROL_BYTES_LE);

static uint8_t s_own_addr_type;
static uint16_t s_conn = BLE_HS_CONN_HANDLE_NONE;
static uint16_t s_h_vehicle, s_h_control;
static esp_timer_handle_t s_retry;

static SemaphoreHandle_t s_lock;
static fleetpulse_v1_VehicleData s_latest;
static int64_t s_latest_at_ms; /* 0: nothing received on this link */

static int gap_event(struct ble_gap_event *event, void *arg);

static int64_t now_ms(void) { return esp_timer_get_time() / 1000; }

static void retry_later(void)
{
    esp_timer_stop(s_retry);
    esp_timer_start_once(s_retry, (uint64_t)FP_CFG_DEVICE_ADAPTER_RETRY_MS * 1000);
}

static void scan(void)
{
    if (s_conn != BLE_HS_CONN_HANDLE_NONE || ble_gap_disc_active()) {
        return;
    }
    struct ble_gap_disc_params params = {
        .itvl = BLE_GAP_SCAN_ITVL_MS(FP_CFG_DEVICE_ADAPTER_SCAN_INTERVAL_MS),
        .window = BLE_GAP_SCAN_WIN_MS(FP_CFG_DEVICE_ADAPTER_SCAN_WINDOW_MS),
        .passive = 1,
        .filter_duplicates = 1,
    };
    int rc = ble_gap_disc(s_own_addr_type, FP_CFG_DEVICE_ADAPTER_SCAN_DURATION_MS, &params, gap_event, NULL);
    if (rc != 0) {
        ESP_LOGW(TAG, "scan: rc=%d", rc);
        retry_later();
    }
}

static void retry(void *arg)
{
    (void)arg;
    scan();
}

static bool is_adapter(const struct ble_gap_disc_desc *d)
{
    struct ble_hs_adv_fields f;
    if (ble_hs_adv_parse_fields(&f, d->data, d->length_data) != 0) {
        return false;
    }
    for (int i = 0; i < f.num_uuids128; i++) {
        if (ble_uuid_cmp(&f.uuids128[i].u, &UUID_SERVICE.u) == 0) {
            return true;
        }
    }
    return false;
}

static void connect(const struct ble_gap_disc_desc *d)
{
    ble_gap_disc_cancel();
    struct ble_gap_conn_params params = {
        .scan_itvl = BLE_GAP_SCAN_ITVL_MS(FP_CFG_DEVICE_ADAPTER_SCAN_INTERVAL_MS),
        .scan_window = BLE_GAP_SCAN_WIN_MS(FP_CFG_DEVICE_ADAPTER_SCAN_WINDOW_MS),
        .itvl_min = BLE_GAP_CONN_ITVL_MS(FP_CFG_PROTOCOL_BLE_ADAPTER_CONNECTION_INTERVAL_MIN_MS),
        .itvl_max = BLE_GAP_CONN_ITVL_MS(FP_CFG_PROTOCOL_BLE_ADAPTER_CONNECTION_INTERVAL_MAX_MS),
        .latency = FP_CFG_PROTOCOL_BLE_ADAPTER_CONNECTION_LATENCY,
        .supervision_timeout = FP_CFG_PROTOCOL_BLE_ADAPTER_CONNECTION_SUPERVISION_TIMEOUT_MS / 10,
        .min_ce_len = 0,
        .max_ce_len = 0,
    };
    int rc = ble_gap_connect(s_own_addr_type, &d->addr, FP_CFG_DEVICE_ADAPTER_SCAN_DURATION_MS, &params, gap_event,
                             NULL);
    if (rc != 0) {
        ESP_LOGW(TAG, "connect: rc=%d", rc);
        retry_later();
    }
}

static void store(const struct os_mbuf *om)
{
    uint8_t buf[fleetpulse_v1_VehicleData_size];
    uint16_t len = 0;
    if (ble_hs_mbuf_to_flat(om, buf, sizeof buf, &len) != 0) {
        return;
    }
    fleetpulse_v1_VehicleData v = fleetpulse_v1_VehicleData_init_zero;
    pb_istream_t in = pb_istream_from_buffer(buf, len);
    if (!pb_decode(&in, fleetpulse_v1_VehicleData_fields, &v)) {
        ESP_LOGW(TAG, "VehicleData: %s", PB_GET_ERROR(&in));
        return;
    }
    xSemaphoreTake(s_lock, portMAX_DELAY);
    s_latest = v;
    s_latest_at_ms = now_ms();
    xSemaphoreGive(s_lock);
}

static int on_read(uint16_t conn, const struct ble_gatt_error *err, struct ble_gatt_attr *attr, void *arg)
{
    (void)conn;
    (void)arg;
    if (err->status == 0 && attr != NULL) {
        store(attr->om);
    }
    return 0;
}

static int on_subscribed(uint16_t conn, const struct ble_gatt_error *err, struct ble_gatt_attr *attr, void *arg)
{
    (void)attr;
    (void)arg;
    if (err->status != 0) {
        ESP_LOGW(TAG, "subscribe: status=%d", err->status);
        ble_gap_terminate(conn, BLE_ERR_REM_USER_CONN_TERM);
        return 0;
    }
    ESP_LOGI(TAG, "subscribed to VehicleData");
    return 0;
}

static int on_control_chr(uint16_t conn, const struct ble_gatt_error *err, const struct ble_gatt_chr *chr, void *arg)
{
    (void)conn;
    (void)arg;
    if (err->status == 0 && chr != NULL) {
        s_h_control = chr->val_handle;
    } else if (err->status == BLE_HS_EDONE && s_h_control == 0) {
        ESP_LOGW(TAG, "adapter has no control characteristic (older firmware)");
    }
    return 0;
}

static int on_chr(uint16_t conn, const struct ble_gatt_error *err, const struct ble_gatt_chr *chr, void *arg)
{
    (void)arg;
    if (err->status == 0 && chr != NULL) {
        s_h_vehicle = chr->val_handle;
        return 0;
    }
    if (err->status != BLE_HS_EDONE || s_h_vehicle == 0) {
        ESP_LOGW(TAG, "no VehicleData characteristic: status=%d", err->status);
        ble_gap_terminate(conn, BLE_ERR_REM_USER_CONN_TERM);
        return 0;
    }
    /* NimBLE servers place the CCCD right after the value of a notifying
     * characteristic. */
    static const uint8_t notify_on[2] = {0x01, 0x00};
    ble_gattc_read(conn, s_h_vehicle, on_read, NULL);
    int rc = ble_gattc_write_flat(conn, s_h_vehicle + 1, notify_on, sizeof notify_on, on_subscribed, NULL);
    if (rc != 0) {
        ESP_LOGW(TAG, "CCCD write: rc=%d", rc);
    }
    ble_gattc_disc_chrs_by_uuid(conn, 1, 0xFFFF, &UUID_CONTROL.u, on_control_chr, NULL);
    return 0;
}

static int gap_event(struct ble_gap_event *event, void *arg)
{
    (void)arg;
    switch (event->type) {
    case BLE_GAP_EVENT_DISC:
        if (event->disc.rssi >= FP_CFG_DEVICE_ADAPTER_MIN_RSSI_DBM && is_adapter(&event->disc)) {
            const uint8_t *a = event->disc.addr.val;
            ESP_LOGI(TAG, "adapter %02X:%02X:%02X:%02X:%02X:%02X, RSSI %d dBm: connecting", a[5], a[4], a[3], a[2],
                     a[1], a[0], event->disc.rssi);
            connect(&event->disc);
        }
        return 0;

    case BLE_GAP_EVENT_DISC_COMPLETE:
        if (s_conn == BLE_HS_CONN_HANDLE_NONE) {
            retry_later();
        }
        return 0;

    case BLE_GAP_EVENT_CONNECT:
        if (event->connect.status != 0) {
            ESP_LOGW(TAG, "connection failed: status=%d", event->connect.status);
            retry_later();
            return 0;
        }
        s_conn = event->connect.conn_handle;
        s_h_vehicle = s_h_control = 0;
        ESP_LOGI(TAG, "linked: handle=%d", s_conn);
        ble_gattc_exchange_mtu(s_conn, NULL, NULL);
        ble_gattc_disc_chrs_by_uuid(s_conn, 1, 0xFFFF, &UUID_VEHICLE.u, on_chr, NULL);
        return 0;

    case BLE_GAP_EVENT_DISCONNECT:
        ESP_LOGI(TAG, "unlinked: reason=0x%x", event->disconnect.reason);
        s_conn = BLE_HS_CONN_HANDLE_NONE;
        s_h_vehicle = s_h_control = 0;
        xSemaphoreTake(s_lock, portMAX_DELAY);
        s_latest_at_ms = 0;
        xSemaphoreGive(s_lock);
        retry_later();
        return 0;

    case BLE_GAP_EVENT_NOTIFY_RX:
        if (event->notify_rx.conn_handle == s_conn && event->notify_rx.attr_handle == s_h_vehicle) {
            store(event->notify_rx.om);
        }
        return 0;

    case BLE_GAP_EVENT_MTU:
        ESP_LOGI(TAG, "MTU %d", event->mtu.value);
        return 0;

    default:
        return 0;
    }
}

void adapter_start(uint8_t own_addr_type)
{
    if (!FP_CFG_DEVICE_ADAPTER_ENABLED) {
        return;
    }
    s_own_addr_type = own_addr_type;
    if (s_lock == NULL) {
        s_lock = xSemaphoreCreateMutex();
        const esp_timer_create_args_t t = {.callback = retry, .name = "adapter_retry"};
        esp_timer_create(&t, &s_retry);
    }
    scan();
}

bool fp_ble_adapter_vehicle(fleetpulse_v1_VehicleData *out)
{
    if (s_lock == NULL) {
        return false;
    }
    xSemaphoreTake(s_lock, portMAX_DELAY);
    bool fresh = s_latest_at_ms != 0 && now_ms() - s_latest_at_ms <= FP_CFG_PROTOCOL_BLE_ADAPTER_STALE_AFTER_MS;
    if (fresh) {
        *out = s_latest;
    }
    xSemaphoreGive(s_lock);
    return fresh;
}

bool fp_ble_adapter_linked(void)
{
    return s_conn != BLE_HS_CONN_HANDLE_NONE;
}

esp_err_t fp_ble_adapter_set_bus(fleetpulse_v1_VehicleBus bus)
{
    if (bus != fleetpulse_v1_VehicleBus_J1939 && bus != fleetpulse_v1_VehicleBus_OBD2) {
        return ESP_ERR_INVALID_ARG;
    }
    if (s_conn == BLE_HS_CONN_HANDLE_NONE || s_h_control == 0) {
        return ESP_ERR_INVALID_STATE;
    }
    fleetpulse_v1_AdapterControl c = {.bus = bus};
    uint8_t buf[fleetpulse_v1_AdapterControl_size];
    pb_ostream_t out = pb_ostream_from_buffer(buf, sizeof buf);
    if (!pb_encode(&out, fleetpulse_v1_AdapterControl_fields, &c)) {
        return ESP_FAIL;
    }
    /* the adapter stores the protocol and restarts; the link comes back by itself */
    int rc = ble_gattc_write_flat(s_conn, s_h_control, buf, (uint16_t)out.bytes_written, NULL, NULL);
    ESP_LOGI(TAG, "AdapterControl bus %d: rc=%d", (int)bus, rc);
    return rc == 0 ? ESP_OK : ESP_FAIL;
}
