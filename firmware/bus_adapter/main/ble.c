// Adapter GATT service (spec §6.14): the module (S3, BLE central) connects,
// reads VehicleData and subscribes to its notifications. One link at a time.
#include "ble.h"

#include <inttypes.h>
#include <stdio.h>
#include <string.h>

#include "ba_config_gen.h"
#include "esp_check.h"
#include "esp_log.h"
#include "esp_mac.h"
#include "esp_timer.h"
#include "host/ble_hs.h"
#include "host/util/util.h"
#include "nimble/nimble_port.h"
#include "nimble/nimble_port_freertos.h"
#include "bus_protocol.h"
#include "pb_decode.h"
#include "pb_encode.h"
#include "services/gap/ble_svc_gap.h"
#include "services/gatt/ble_svc_gatt.h"

#define CFG(x) BA_CFG_PROTOCOL_BLE_##x

static const char *TAG = "ble";

_Static_assert(fleetpulse_v1_VehicleData_size <= CFG(MTU_PREFERRED) - 3, "VehicleData exceeds one ATT payload");

static const ble_uuid128_t UUID_SERVICE = BLE_UUID128_INIT(CFG(ADAPTER_UUIDS_SERVICE_BYTES_LE));
static const ble_uuid128_t UUID_VEHICLE = BLE_UUID128_INIT(CFG(ADAPTER_UUIDS_VEHICLE_DATA_BYTES_LE));
static const ble_uuid128_t UUID_CONTROL = BLE_UUID128_INIT(CFG(ADAPTER_UUIDS_CONTROL_BYTES_LE));

static char s_name[sizeof(CFG(ADAPTER_DEVICE_NAME_PREFIX)) + 4];
static uint8_t s_own_addr_type;
static int s_links;  // the module, plus a phone or laptop for service (CONFIG_BT_NIMBLE_MAX_CONNECTIONS)
static uint16_t s_h_vehicle, s_h_control;
static ba_ble_snapshot_fn s_snapshot;
static esp_timer_handle_t s_notify_timer;

static int gap_event(struct ble_gap_event *event, void *arg);

static int encode(uint8_t *buf, size_t cap, size_t *len) {
    fleetpulse_v1_VehicleData v = fleetpulse_v1_VehicleData_init_zero;
    s_snapshot(&v);
    pb_ostream_t out = pb_ostream_from_buffer(buf, cap);
    if (!pb_encode(&out, fleetpulse_v1_VehicleData_fields, &v)) {
        ESP_LOGE(TAG, "encode: %s", PB_GET_ERROR(&out));
        return -1;
    }
    *len = out.bytes_written;
    return 0;
}

static int vehicle_access(uint16_t conn, uint16_t attr, struct ble_gatt_access_ctxt *ctxt, void *arg) {
    (void)conn;
    (void)attr;
    (void)arg;
    if (ctxt->op != BLE_GATT_ACCESS_OP_READ_CHR) return BLE_ATT_ERR_UNLIKELY;
    uint8_t buf[fleetpulse_v1_VehicleData_size];
    size_t len;
    if (encode(buf, sizeof buf, &len) != 0) return BLE_ATT_ERR_UNLIKELY;
    return os_mbuf_append(ctxt->om, buf, len) == 0 ? 0 : BLE_ATT_ERR_INSUFFICIENT_RES;
}

// AdapterControl: the bus protocol chosen in the app (forwarded by the module).
static int control_access(uint16_t conn, uint16_t attr, struct ble_gatt_access_ctxt *ctxt, void *arg) {
    (void)conn;
    (void)attr;
    (void)arg;
    if (ctxt->op != BLE_GATT_ACCESS_OP_WRITE_CHR) return BLE_ATT_ERR_UNLIKELY;
    uint8_t buf[fleetpulse_v1_AdapterControl_size + 1];
    uint16_t len = 0;
    if (ble_hs_mbuf_to_flat(ctxt->om, buf, sizeof buf, &len) != 0) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
    fleetpulse_v1_AdapterControl c = fleetpulse_v1_AdapterControl_init_zero;
    pb_istream_t in = pb_istream_from_buffer(buf, len);
    if (!pb_decode(&in, fleetpulse_v1_AdapterControl_fields, &c)) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
    printf("[ble] AdapterControl: bus %s\n", bus_protocol_name(c.bus));
    return bus_protocol_set(c.bus) == ESP_OK ? 0 : BLE_ATT_ERR_VALUE_NOT_ALLOWED;
}

static const struct ble_gatt_svc_def SERVICES[] = {
    {
        .type = BLE_GATT_SVC_TYPE_PRIMARY,
        .uuid = &UUID_SERVICE.u,
        .characteristics =
            (struct ble_gatt_chr_def[]){
                {
                    .uuid = &UUID_VEHICLE.u,
                    .access_cb = vehicle_access,
                    .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_NOTIFY,
                    .val_handle = &s_h_vehicle,
                },
                {
                    .uuid = &UUID_CONTROL.u,
                    .access_cb = control_access,
                    .flags = BLE_GATT_CHR_F_WRITE,
                    .val_handle = &s_h_control,
                },
                {0},
            },
    },
    {0},
};

// Every subscribed link gets the current value (NimBLE reads it through vehicle_access).
static void notify(void *arg) {
    (void)arg;
    if (s_links > 0) ble_gatts_chr_updated(s_h_vehicle);
}

static void advertise(void) {
    struct ble_hs_adv_fields adv = {
        .flags = BLE_HS_ADV_F_DISC_GEN | BLE_HS_ADV_F_BREDR_UNSUP,
        .uuids128 = &UUID_SERVICE,
        .num_uuids128 = 1,
        .uuids128_is_complete = 1,
    };
    struct ble_hs_adv_fields rsp = {
        .name = (uint8_t *)s_name,
        .name_len = (uint8_t)strlen(s_name),
        .name_is_complete = 1,
    };
    struct ble_gap_adv_params params = {
        .conn_mode = BLE_GAP_CONN_MODE_UND,
        .disc_mode = BLE_GAP_DISC_MODE_GEN,
        .itvl_min = BLE_GAP_ADV_ITVL_MS(CFG(ADAPTER_ADVERTISING_INTERVAL_MS)),
        .itvl_max = BLE_GAP_ADV_ITVL_MS(CFG(ADAPTER_ADVERTISING_INTERVAL_MS)),
    };
    int rc = ble_gap_adv_set_fields(&adv);
    if (rc == 0) rc = ble_gap_adv_rsp_set_fields(&rsp);
    if (rc == 0) rc = ble_gap_adv_start(s_own_addr_type, NULL, BLE_HS_FOREVER, &params, gap_event, NULL);
    if (rc != 0) {
        ESP_LOGE(TAG, "advertising: rc=%d", rc);
        return;
    }
    printf("[ble] advertising as %s\n", s_name);
}

static int gap_event(struct ble_gap_event *event, void *arg) {
    (void)arg;
    switch (event->type) {
    case BLE_GAP_EVENT_CONNECT:
        if (event->connect.status != 0) {
            advertise();
            return 0;
        }
        s_links++;
        struct ble_gap_conn_desc desc;
        if (ble_gap_conn_find(event->connect.conn_handle, &desc) == 0) {
            const uint8_t *a = desc.peer_id_addr.val;
            printf("[ble] connected: %02X:%02X:%02X:%02X:%02X:%02X (%d link%s)\n", a[5], a[4], a[3], a[2], a[1],
                   a[0], s_links, s_links == 1 ? "" : "s");
        }
        if (s_links < CONFIG_BT_NIMBLE_MAX_CONNECTIONS) advertise();  // room for a service client
        return 0;
    case BLE_GAP_EVENT_DISCONNECT:
        if (s_links > 0) s_links--;
        printf("[ble] disconnected: reason 0x%x (%d link%s)\n", event->disconnect.reason, s_links,
               s_links == 1 ? "" : "s");
        if (!ble_gap_adv_active()) advertise();
        return 0;
    case BLE_GAP_EVENT_SUBSCRIBE:
        if (event->subscribe.attr_handle == s_h_vehicle)
            printf("[ble] VehicleData notifications %s\n", event->subscribe.cur_notify ? "on" : "off");
        return 0;
    case BLE_GAP_EVENT_MTU:
        printf("[ble] MTU %d\n", event->mtu.value);
        return 0;
    case BLE_GAP_EVENT_ADV_COMPLETE:
        advertise();
        return 0;
    default:
        return 0;
    }
}

static void on_sync(void) {
    int rc = ble_hs_util_ensure_addr(0);
    if (rc == 0) rc = ble_hs_id_infer_auto(0, &s_own_addr_type);
    if (rc != 0) {
        ESP_LOGE(TAG, "address: rc=%d", rc);
        return;
    }
    advertise();
}

static void host_task(void *arg) {
    (void)arg;
    nimble_port_run();
    nimble_port_freertos_deinit();
}

bool ba_ble_linked(void) { return s_links > 0; }

const char *ba_ble_name(void) { return s_name; }

esp_err_t ba_ble_start(ba_ble_snapshot_fn snapshot) {
    s_snapshot = snapshot;
    uint8_t mac[6];
    ESP_RETURN_ON_ERROR(esp_read_mac(mac, ESP_MAC_BT), TAG, "MAC");
    snprintf(s_name, sizeof s_name, "%s%02X%02X", CFG(ADAPTER_DEVICE_NAME_PREFIX), mac[4], mac[5]);

    ESP_RETURN_ON_ERROR(nimble_port_init(), TAG, "NimBLE");
    ble_hs_cfg.sync_cb = on_sync;
    ble_svc_gap_init();
    ble_svc_gatt_init();
    ESP_RETURN_ON_FALSE(ble_gatts_count_cfg(SERVICES) == 0, ESP_FAIL, TAG, "GATT count");
    ESP_RETURN_ON_FALSE(ble_gatts_add_svcs(SERVICES) == 0, ESP_FAIL, TAG, "GATT add");
    ESP_RETURN_ON_FALSE(ble_svc_gap_device_name_set(s_name) == 0, ESP_FAIL, TAG, "name");

    const esp_timer_create_args_t t = {.callback = notify, .name = "vd_notify"};
    ESP_RETURN_ON_ERROR(esp_timer_create(&t, &s_notify_timer), TAG, "timer");
    ESP_RETURN_ON_ERROR(esp_timer_start_periodic(s_notify_timer, (uint64_t)CFG(ADAPTER_NOTIFY_PERIOD_MS) * 1000),
                        TAG, "timer start");
    nimble_port_freertos_init(host_task);
    return ESP_OK;
}
