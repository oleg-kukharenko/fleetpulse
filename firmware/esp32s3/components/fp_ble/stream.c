/*
 * Outbox -> phone (spec §6.10, §6.11). One mechanism for replay and live data:
 * cursors walk the pending records of fp_outbox, events first (indication,
 * one at a time, confirmed), then summaries (notification). A reconnect
 * resets the cursors, so everything not yet ACKed is sent again; ACKs remove
 * records from the outbox, never from under the cursors.
 */
#include <inttypes.h>
#include <string.h>

#include "ble_internal.h"
#include "esp_log.h"
#include "os/os_mbuf.h"
#include "fp_config_gen.h"
#include "fp_outbox.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "freertos/task.h"
#include "pb_encode.h"

static const char *TAG = "fp_ble";

#define BUF_SIZE (fleetpulse_v1_Summary_size > fleetpulse_v1_Event_size ? fleetpulse_v1_Summary_size \
                                                                         : fleetpulse_v1_Event_size)

static TaskHandle_t s_task;
static SemaphoreHandle_t s_indicated;
static volatile bool s_indicate_ok;
static volatile bool s_reset_cursors;
static uint32_t s_sent_event, s_sent_summary; /* last sent seq, 0 = none */
static uint32_t s_oversize;

void fp_ble_outbox_changed(void)
{
    if (s_task) {
        xTaskNotifyGive(s_task);
    }
}

void stream_on_connect(void)
{
    s_reset_cursors = true;
    fp_ble_outbox_changed();
}

void stream_on_disconnect(void)
{
    s_reset_cursors = true;
    s_indicate_ok = false;
    xSemaphoreGive(s_indicated); /* release a waiting indication */
}

void stream_on_subscribe(void)
{
    fp_ble_outbox_changed();
}

void stream_on_indicate_done(bool ok)
{
    s_indicate_ok = ok;
    xSemaphoreGive(s_indicated);
}

/* The first pending record after the cursor; false when there is none. */
static bool next_after(fp_outbox_kind_t kind, uint32_t cursor, uint32_t *seq, uint8_t *buf, uint16_t *len)
{
    for (uint32_t i = 0; fp_outbox_get(kind, i, seq, buf, BUF_SIZE, len); i++) {
        if (*seq > cursor) {
            return true;
        }
    }
    return false;
}

/* Leave buffers for ATT responses (command writes / reads, DeviceInfo): a
 * long replay must never starve them. Returns false (after a short wait)
 * when the pool is below the reserve. */
static bool room_to_send(void)
{
    if (os_msys_num_free() >= FP_CFG_PROTOCOL_BLE_STREAM_RESERVE_MBUFS) {
        return true;
    }
    vTaskDelay(pdMS_TO_TICKS(FP_CFG_PROTOCOL_BLE_STREAM_BUSY_RETRY_MS));
    return false;
}

static bool fits(uint16_t len, uint32_t seq)
{
    if (len + 3 <= g_link.mtu) {
        return true;
    }
    s_oversize++; /* stays in the outbox: sent again after a reconnect */
    ESP_LOGE(TAG, "record #%" PRIu32 " (%u B) exceeds MTU %u", seq, len, g_link.mtu);
    return false;
}

/* One event by indication; true when the phone confirmed it. */
static bool send_event(void)
{
    uint8_t buf[BUF_SIZE];
    uint32_t seq;
    uint16_t len;
    if (!g_link.sub_events || !next_after(FP_OUTBOX_EVENT, s_sent_event, &seq, buf, &len)) {
        return false;
    }
    if (!room_to_send()) {
        return true; /* try again */
    }
    if (!fits(len, seq)) {
        s_sent_event = seq;
        return true;
    }
    xSemaphoreTake(s_indicated, 0);
    struct os_mbuf *om = ble_hs_mbuf_from_flat(buf, len);
    if (!om || ble_gatts_indicate_custom(g_link.conn, g_h_events, om) != 0) {
        vTaskDelay(pdMS_TO_TICKS(FP_CFG_PROTOCOL_BLE_STREAM_BUSY_RETRY_MS));
        return true; /* try again */
    }
    if (xSemaphoreTake(s_indicated, pdMS_TO_TICKS(FP_CFG_PROTOCOL_BLE_STREAM_INDICATE_TIMEOUT_MS)) == pdTRUE &&
        s_indicate_ok) {
        s_sent_event = seq;
        return true;
    }
    return false; /* no confirmation: the link is going down */
}

/* One summary by notification. */
static bool send_summary(void)
{
    uint8_t buf[BUF_SIZE];
    uint32_t seq;
    uint16_t len;
    if (!g_link.sub_summaries || !next_after(FP_OUTBOX_SUMMARY, s_sent_summary, &seq, buf, &len)) {
        return false;
    }
    if (!room_to_send()) {
        return true; /* try again */
    }
    if (!fits(len, seq)) {
        s_sent_summary = seq;
        return true;
    }
    struct os_mbuf *om = ble_hs_mbuf_from_flat(buf, len);
    if (om && ble_gatts_notify_custom(g_link.conn, g_h_summary, om) == 0) {
        s_sent_summary = seq;
    } else {
        vTaskDelay(pdMS_TO_TICKS(FP_CFG_PROTOCOL_BLE_STREAM_BUSY_RETRY_MS)); /* controller busy */
    }
    return true;
}

static void send_status(void)
{
    fleetpulse_v1_OutboxStatus st;
    fp_outbox_status(&st);
    uint8_t buf[fleetpulse_v1_OutboxStatus_size];
    pb_ostream_t out = pb_ostream_from_buffer(buf, sizeof buf);
    if (!pb_encode(&out, fleetpulse_v1_OutboxStatus_fields, &st)) {
        return;
    }
    struct os_mbuf *om = ble_hs_mbuf_from_flat(buf, out.bytes_written);
    if (om) {
        ble_gatts_notify_custom(g_link.conn, g_h_status, om);
    }
}

static void stream_task(void *arg)
{
    (void)arg;
    TickType_t last_status = xTaskGetTickCount();
    for (;;) {
        ulTaskNotifyTake(pdTRUE, pdMS_TO_TICKS(FP_CFG_PROTOCOL_BLE_STREAM_STATUS_PERIOD_MS));
        if (s_reset_cursors) {
            s_reset_cursors = false;
            s_sent_event = s_sent_summary = 0;
        }
        /* Events before summaries; a new event interrupts the summaries. */
        while (g_link.conn != BLE_HS_CONN_HANDLE_NONE && !s_reset_cursors) {
            if (send_event()) {
                continue;
            }
            if (!send_summary()) {
                break;
            }
        }
        if (g_link.conn != BLE_HS_CONN_HANDLE_NONE && g_link.sub_status &&
            xTaskGetTickCount() - last_status >= pdMS_TO_TICKS(FP_CFG_PROTOCOL_BLE_STREAM_STATUS_PERIOD_MS)) {
            send_status();
            last_status = xTaskGetTickCount();
        }
    }
}

esp_err_t stream_start(void)
{
    s_indicated = xSemaphoreCreateBinary();
    if (!s_indicated) {
        return ESP_ERR_NO_MEM;
    }
    BaseType_t ok = xTaskCreatePinnedToCore(stream_task, "ble_tx", FP_CFG_DEVICE_TASKS_BLE_TX_STACK_BYTES, NULL,
                                            FP_CFG_DEVICE_TASKS_BLE_TX_PRIORITY, &s_task,
                                            FP_CFG_DEVICE_TASKS_BLE_TX_CORE);
    return ok == pdPASS ? ESP_OK : ESP_ERR_NO_MEM;
}
