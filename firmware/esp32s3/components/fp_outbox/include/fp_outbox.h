/*
 * fp_outbox — the device side of at-least-once delivery (spec §6.10, ADR 0003):
 * events and summaries are numbered, encoded and kept in PSRAM rings until
 * the gateway acknowledges them; the device identity (seq_epoch, boot_id,
 * sequence counters) lives in NVS.
 */
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "esp_err.h"
#include "fleetpulse/v1/fleetpulse.pb.h"

typedef enum { FP_OUTBOX_EVENT, FP_OUTBOX_SUMMARY } fp_outbox_kind_t;

/* Called after a record is stored (from the adding task): must not block. */
typedef void (*fp_outbox_listener_t)(fp_outbox_kind_t kind, uint32_t seq, const uint8_t *data, uint16_t len,
                                     void *ctx);

/* Load the identity (new seq_epoch on first boot, boot_id + 1), allocate the rings. */
esp_err_t fp_outbox_start(void);
void fp_outbox_set_listener(fp_outbox_listener_t listener, void *ctx);

uint32_t fp_outbox_seq_epoch(void);
uint32_t fp_outbox_boot_id(void);

/* Assign seq / seq_epoch / boot_id, encode and store. */
esp_err_t fp_outbox_add_event(fleetpulse_v1_Event *event);
esp_err_t fp_outbox_add_summary(fleetpulse_v1_Summary *summary);

/* Drop everything acknowledged by the gateway (CMD_ACK). */
void fp_outbox_ack(uint32_t events_up_to, uint32_t summaries_up_to);

/* Write the sequence counters now (e.g. at TRIP_END). */
void fp_outbox_persist(void);

void fp_outbox_status(fleetpulse_v1_OutboxStatus *out);

/* Copy of pending record i (0 = oldest), for replay; false past the end. */
bool fp_outbox_get(fp_outbox_kind_t kind, uint32_t i, uint32_t *seq, uint8_t *buf, uint16_t buf_size,
                   uint16_t *len);
