/* The FleetPulse GATT service (spec §6.11): table and access handlers. */
#include <string.h>

#include "ble_internal.h"
#include "esp_log.h"
#include "fp_config_gen.h"
#include "fp_outbox.h"
#include "pb_decode.h"
#include "pb_encode.h"
#include "services/gatt/ble_svc_gatt.h"

static const char *TAG = "fp_ble";

/* Every message sent over GATT must fit one ATT payload at the preferred MTU
 * (ATT header 3 bytes); the build fails otherwise. */
#define PAYLOAD_MAX (FP_CFG_PROTOCOL_BLE_MTU_PREFERRED - 3)
_Static_assert(fleetpulse_v1_Summary_size <= PAYLOAD_MAX, "Summary exceeds one ATT payload");
_Static_assert(fleetpulse_v1_Event_size <= PAYLOAD_MAX, "Event exceeds one ATT payload");
_Static_assert(fleetpulse_v1_DeviceInfo_size <= PAYLOAD_MAX, "DeviceInfo exceeds one ATT payload");
_Static_assert(fleetpulse_v1_OutboxStatus_size <= PAYLOAD_MAX, "OutboxStatus exceeds one ATT payload");
_Static_assert(fleetpulse_v1_CommandResult_size <= PAYLOAD_MAX, "CommandResult exceeds one ATT payload");

static const ble_uuid128_t UUID_SERVICE = BLE_UUID128_INIT(FP_CFG_PROTOCOL_BLE_UUIDS_SERVICE_BYTES_LE);
static const ble_uuid128_t UUID_DEVICE_INFO = BLE_UUID128_INIT(FP_CFG_PROTOCOL_BLE_UUIDS_DEVICE_INFO_BYTES_LE);
static const ble_uuid128_t UUID_SUMMARY = BLE_UUID128_INIT(FP_CFG_PROTOCOL_BLE_UUIDS_SUMMARY_STREAM_BYTES_LE);
static const ble_uuid128_t UUID_EVENTS = BLE_UUID128_INIT(FP_CFG_PROTOCOL_BLE_UUIDS_EVENT_STREAM_BYTES_LE);
static const ble_uuid128_t UUID_COMMAND = BLE_UUID128_INIT(FP_CFG_PROTOCOL_BLE_UUIDS_COMMAND_BYTES_LE);
static const ble_uuid128_t UUID_STATUS = BLE_UUID128_INIT(FP_CFG_PROTOCOL_BLE_UUIDS_OUTBOX_STATUS_BYTES_LE);

uint16_t g_h_summary, g_h_events, g_h_status;
static uint16_t s_h_device_info, s_h_command;

/* The result of the last command, returned by a read of Command. */
static uint8_t s_result[fleetpulse_v1_CommandResult_size];
static uint16_t s_result_len;

static int append_encoded(struct ble_gatt_access_ctxt *ctxt, const pb_msgdesc_t *fields, const void *msg)
{
    uint8_t buf[PAYLOAD_MAX];
    pb_ostream_t out = pb_ostream_from_buffer(buf, sizeof buf);
    if (!pb_encode(&out, fields, msg)) {
        ESP_LOGE(TAG, "encode: %s", PB_GET_ERROR(&out));
        return BLE_ATT_ERR_UNLIKELY;
    }
    return os_mbuf_append(ctxt->om, buf, out.bytes_written) == 0 ? 0 : BLE_ATT_ERR_INSUFFICIENT_RES;
}

static int command_write(struct ble_gatt_access_ctxt *ctxt)
{
    uint8_t buf[fleetpulse_v1_Command_size];
    uint16_t len = 0;
    if (ble_hs_mbuf_to_flat(ctxt->om, buf, sizeof buf, &len) != 0) {
        return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
    }
    fleetpulse_v1_Command cmd = fleetpulse_v1_Command_init_zero;
    fleetpulse_v1_CommandResult res = fleetpulse_v1_CommandResult_init_zero;
    pb_istream_t in = pb_istream_from_buffer(buf, len);
    if (!pb_decode(&in, fleetpulse_v1_Command_fields, &cmd)) {
        res.error_code = fleetpulse_v1_CommandError_MALFORMED;
        strncpy(res.message, PB_GET_ERROR(&in), sizeof res.message - 1);
    } else {
        res.type = cmd.type;
        g_cb.on_command(&cmd, &res, g_cb.ctx);
    }
    pb_ostream_t out = pb_ostream_from_buffer(s_result, sizeof s_result);
    s_result_len = pb_encode(&out, fleetpulse_v1_CommandResult_fields, &res) ? (uint16_t)out.bytes_written : 0;
    ESP_LOGI(TAG, "command %d: %s%s%s", (int)cmd.type, res.ok ? "ok" : "refused", res.message[0] ? ", " : "",
             res.message);
    return 0;
}

static int access(uint16_t conn, uint16_t attr, struct ble_gatt_access_ctxt *ctxt, void *arg)
{
    (void)conn;
    (void)arg;
    if (attr == s_h_device_info && ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR) {
        fleetpulse_v1_DeviceInfo info = fleetpulse_v1_DeviceInfo_init_zero;
        g_cb.device_info(&info, g_cb.ctx);
        return append_encoded(ctxt, fleetpulse_v1_DeviceInfo_fields, &info);
    }
    if (attr == g_h_status && ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR) {
        fleetpulse_v1_OutboxStatus st;
        fp_outbox_status(&st);
        return append_encoded(ctxt, fleetpulse_v1_OutboxStatus_fields, &st);
    }
    if (attr == s_h_command && ctxt->op == BLE_GATT_ACCESS_OP_WRITE_CHR) {
        return command_write(ctxt);
    }
    if (attr == s_h_command && ctxt->op == BLE_GATT_ACCESS_OP_READ_CHR) {
        return os_mbuf_append(ctxt->om, s_result, s_result_len) == 0 ? 0 : BLE_ATT_ERR_INSUFFICIENT_RES;
    }
    /* Summary / event values are only notified / indicated. */
    return BLE_ATT_ERR_READ_NOT_PERMITTED;
}

static const struct ble_gatt_svc_def SERVICES[] = {
    {
        .type = BLE_GATT_SVC_TYPE_PRIMARY,
        .uuid = &UUID_SERVICE.u,
        .characteristics =
            (struct ble_gatt_chr_def[]){
                {.uuid = &UUID_DEVICE_INFO.u, .access_cb = access, .flags = BLE_GATT_CHR_F_READ,
                 .val_handle = &s_h_device_info},
                {.uuid = &UUID_SUMMARY.u, .access_cb = access, .flags = BLE_GATT_CHR_F_NOTIFY,
                 .val_handle = &g_h_summary},
                {.uuid = &UUID_EVENTS.u, .access_cb = access, .flags = BLE_GATT_CHR_F_INDICATE,
                 .val_handle = &g_h_events},
                {.uuid = &UUID_COMMAND.u, .access_cb = access, .flags = BLE_GATT_CHR_F_WRITE | BLE_GATT_CHR_F_READ,
                 .val_handle = &s_h_command},
                {.uuid = &UUID_STATUS.u, .access_cb = access, .flags = BLE_GATT_CHR_F_READ | BLE_GATT_CHR_F_NOTIFY,
                 .val_handle = &g_h_status},
                {0},
            },
    },
    {0},
};

esp_err_t gatt_init(void)
{
    ble_svc_gatt_init();
    int rc = ble_gatts_count_cfg(SERVICES);
    if (rc == 0) {
        rc = ble_gatts_add_svcs(SERVICES);
    }
    if (rc != 0) {
        ESP_LOGE(TAG, "GATT service: rc=%d", rc);
        return ESP_FAIL;
    }
    return ESP_OK;
}
