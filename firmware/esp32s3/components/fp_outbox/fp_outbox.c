#include "fp_outbox.h"

#include <string.h>

#include "esp_check.h"
#include "esp_heap_caps.h"
#include "esp_log.h"
#include "esp_random.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "nvs.h"
#include "pb_decode.h"
#include "pb_encode.h"

#include "fp_config_gen.h"
#include "ring.h"

static const char *TAG = "fp_outbox";

#define NVS_NAMESPACE "fp_outbox"
#define EVENT_SLOT (RING_SLOT_OVERHEAD + fleetpulse_v1_Event_size)
#define SUMMARY_SLOT (RING_SLOT_OVERHEAD + fleetpulse_v1_Summary_size)

typedef struct {
    ring_t ring;
    const char *key;   /* NVS key of the counter */
    uint32_t next;     /* next sequence number */
    uint32_t saved;    /* value in NVS */
    uint32_t last_acked;
} stream_t;

static stream_t s_events = {.key = "seq"}, s_summaries = {.key = "sseq"};
static SemaphoreHandle_t s_lock;
static uint32_t s_seq_epoch, s_boot_id;
static fp_outbox_listener_t s_listener;
static void *s_listener_ctx;

static esp_err_t nvs_u32(nvs_handle_t h, const char *key, uint32_t *value, bool *found)
{
    esp_err_t err = nvs_get_u32(h, key, value);
    *found = err == ESP_OK;
    return err == ESP_ERR_NVS_NOT_FOUND ? ESP_OK : err;
}

static void save_counter(stream_t *st)
{
    nvs_handle_t h;
    if (nvs_open(NVS_NAMESPACE, NVS_READWRITE, &h) != ESP_OK) {
        return;
    }
    if (nvs_set_u32(h, st->key, st->next) == ESP_OK && nvs_commit(h) == ESP_OK) {
        st->saved = st->next;
    }
    nvs_close(h);
}

static esp_err_t load_identity(void)
{
    nvs_handle_t h;
    ESP_RETURN_ON_ERROR(nvs_open(NVS_NAMESPACE, NVS_READWRITE, &h), TAG, "nvs");
    bool found;
    esp_err_t err = nvs_u32(h, "epoch", &s_seq_epoch, &found);
    if (err == ESP_OK && !found) {
        do {
            s_seq_epoch = esp_random(); /* first boot after an NVS erase */
        } while (s_seq_epoch == 0);
        err = nvs_set_u32(h, "epoch", s_seq_epoch);
    }
    if (err == ESP_OK) {
        err = nvs_u32(h, "boot", &s_boot_id, &found);
    }
    if (err == ESP_OK) {
        s_boot_id = found ? s_boot_id + 1 : 1;
        err = nvs_set_u32(h, "boot", s_boot_id);
    }
    stream_t *streams[] = {&s_events, &s_summaries};
    for (int i = 0; i < 2 && err == ESP_OK; i++) {
        uint32_t saved;
        err = nvs_u32(h, streams[i]->key, &saved, &found);
        /* up to persist_every - 1 numbers may have been used after the save */
        streams[i]->next = found ? saved + FP_CFG_DEVICE_OUTBOX_SEQ_PERSIST_EVERY : 1;
        if (err == ESP_OK) {
            err = nvs_set_u32(h, streams[i]->key, streams[i]->next);
            streams[i]->saved = streams[i]->next;
        }
    }
    if (err == ESP_OK) {
        err = nvs_commit(h);
    }
    nvs_close(h);
    return err;
}

static esp_err_t alloc_ring(ring_t *r, size_t slot, uint32_t capacity)
{
    uint8_t *mem = heap_caps_malloc(slot * capacity, MALLOC_CAP_SPIRAM);
    ESP_RETURN_ON_FALSE(mem, ESP_ERR_NO_MEM, TAG, "%u x %u B in PSRAM", (unsigned)capacity, (unsigned)slot);
    ring_init(r, mem, slot, capacity);
    return ESP_OK;
}

esp_err_t fp_outbox_start(void)
{
    s_lock = xSemaphoreCreateMutex();
    ESP_RETURN_ON_FALSE(s_lock, ESP_ERR_NO_MEM, TAG, "lock");
    ESP_RETURN_ON_ERROR(load_identity(), TAG, "identity");
    ESP_RETURN_ON_ERROR(alloc_ring(&s_events.ring, EVENT_SLOT, FP_CFG_DEVICE_OUTBOX_EVENT_CAPACITY), TAG, "events");
    ESP_RETURN_ON_ERROR(alloc_ring(&s_summaries.ring, SUMMARY_SLOT, FP_CFG_DEVICE_OUTBOX_SUMMARY_CAPACITY), TAG,
                        "summaries");
    ESP_LOGI(TAG, "seq_epoch %08" PRIx32 ", boot_id %" PRIu32 ", next seq %" PRIu32 " / summary %" PRIu32,
             s_seq_epoch, s_boot_id, s_events.next, s_summaries.next);
    return ESP_OK;
}

void fp_outbox_set_listener(fp_outbox_listener_t listener, void *ctx)
{
    s_listener_ctx = ctx;
    s_listener = listener;
}

uint32_t fp_outbox_seq_epoch(void)
{
    return s_seq_epoch;
}

uint32_t fp_outbox_boot_id(void)
{
    return s_boot_id;
}

static esp_err_t add(stream_t *st, fp_outbox_kind_t kind, const pb_msgdesc_t *fields, void *msg, uint32_t *seq_field)
{
    uint8_t buf[fleetpulse_v1_Summary_size > fleetpulse_v1_Event_size ? fleetpulse_v1_Summary_size
                                                                       : fleetpulse_v1_Event_size];
    xSemaphoreTake(s_lock, portMAX_DELAY);
    *seq_field = st->next;
    pb_ostream_t out = pb_ostream_from_buffer(buf, sizeof buf);
    bool ok = pb_encode(&out, fields, msg);
    if (ok) {
        ok = ring_push(&st->ring, st->next, buf, (uint16_t)out.bytes_written);
    }
    uint32_t seq = st->next;
    if (ok) {
        st->next++;
        if (st->next - st->saved >= FP_CFG_DEVICE_OUTBOX_SEQ_PERSIST_EVERY) {
            save_counter(st);
        }
    }
    xSemaphoreGive(s_lock);
    if (!ok) {
        ESP_LOGE(TAG, "record not stored: %s", PB_GET_ERROR(&out));
        return ESP_FAIL;
    }
    if (s_listener) {
        s_listener(kind, seq, buf, (uint16_t)out.bytes_written, s_listener_ctx);
    }
    return ESP_OK;
}

esp_err_t fp_outbox_add_event(fleetpulse_v1_Event *e)
{
    e->seq_epoch = s_seq_epoch;
    e->boot_id = s_boot_id;
    return add(&s_events, FP_OUTBOX_EVENT, fleetpulse_v1_Event_fields, e, &e->seq);
}

esp_err_t fp_outbox_add_summary(fleetpulse_v1_Summary *s)
{
    s->boot_id = s_boot_id;
    return add(&s_summaries, FP_OUTBOX_SUMMARY, fleetpulse_v1_Summary_fields, s, &s->seq);
}

void fp_outbox_ack(uint32_t events_up_to, uint32_t summaries_up_to)
{
    xSemaphoreTake(s_lock, portMAX_DELAY);
    ring_ack(&s_events.ring, events_up_to);
    ring_ack(&s_summaries.ring, summaries_up_to);
    if (events_up_to > s_events.last_acked) s_events.last_acked = events_up_to;
    if (summaries_up_to > s_summaries.last_acked) s_summaries.last_acked = summaries_up_to;
    xSemaphoreGive(s_lock);
}

void fp_outbox_persist(void)
{
    xSemaphoreTake(s_lock, portMAX_DELAY);
    save_counter(&s_events);
    save_counter(&s_summaries);
    xSemaphoreGive(s_lock);
}

/* Age of the oldest pending record, from its uptime_ms. */
static uint32_t oldest_age_ms(void)
{
    uint32_t seq;
    const uint8_t *data;
    uint16_t len;
    uint64_t oldest = UINT64_MAX;
    if (ring_get(&s_events.ring, 0, &seq, &data, &len)) {
        fleetpulse_v1_Event e = fleetpulse_v1_Event_init_zero;
        pb_istream_t in = pb_istream_from_buffer(data, len);
        if (pb_decode(&in, fleetpulse_v1_Event_fields, &e)) oldest = e.uptime_ms;
    }
    if (ring_get(&s_summaries.ring, 0, &seq, &data, &len)) {
        fleetpulse_v1_Summary s = fleetpulse_v1_Summary_init_zero;
        pb_istream_t in = pb_istream_from_buffer(data, len);
        if (pb_decode(&in, fleetpulse_v1_Summary_fields, &s) && s.uptime_ms < oldest) oldest = s.uptime_ms;
    }
    uint64_t now = (uint64_t)(esp_timer_get_time() / 1000);
    return oldest == UINT64_MAX || oldest > now ? 0 : (uint32_t)(now - oldest);
}

void fp_outbox_status(fleetpulse_v1_OutboxStatus *out)
{
    xSemaphoreTake(s_lock, portMAX_DELAY);
    *out = (fleetpulse_v1_OutboxStatus){
        .events_pending = s_events.ring.count,
        .summaries_pending = s_summaries.ring.count,
        .oldest_age_ms = oldest_age_ms(),
        .dropped_summaries = s_summaries.ring.dropped,
        .last_acked_event_seq = s_events.last_acked,
    };
    xSemaphoreGive(s_lock);
}

bool fp_outbox_get(fp_outbox_kind_t kind, uint32_t i, uint32_t *seq, uint8_t *buf, uint16_t buf_size,
                   uint16_t *len)
{
    stream_t *st = kind == FP_OUTBOX_EVENT ? &s_events : &s_summaries;
    const uint8_t *data;
    xSemaphoreTake(s_lock, portMAX_DELAY);
    bool ok = ring_get(&st->ring, i, seq, &data, len) && *len <= buf_size;
    if (ok) {
        memcpy(buf, data, *len);
    }
    xSemaphoreGive(s_lock);
    return ok;
}
