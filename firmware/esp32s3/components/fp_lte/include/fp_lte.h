/*
 * fp_lte — the second uplink (spec R16): SIM7600E HAT on UART2 through
 * esp_modem. The modem is powered on (PWRKEY pulse; the firmware finds which
 * control line is PWR) and watched with AT commands. When the phone gateway
 * has been gone for lte.fallback_after_ms, the module brings up PPP, takes the
 * wall clock from NTP and uploads its outbox to the server itself
 * (TelemetryBatch, gateway "lte"); the IngestAck acknowledges the records as
 * the phone's CMD_ACK would. The phone back: PPP is closed. Pins, timings,
 * APN, server: config/device.yaml gpio.lte_*, lte; the ingest token comes from
 * the build environment (FP_INGEST_TOKEN), never from the repository.
 */
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "esp_err.h"

typedef struct {
    bool answering;       /* the modem answers AT */
    int pwrkey_gpio;      /* the line that powered it on; -1: was already on */
    char model[32];
    char imei[20];
    bool sim_ready;
    int rssi_dbm;         /* 0: unknown */
    bool registered;
    char operator_name[32];
    bool data;            /* PPP up (uploading instead of the phone) */
    char ip[16];
    uint32_t batches_sent, records_acked, upload_errors;
} fp_lte_status_t;

esp_err_t fp_lte_start(void);
void fp_lte_status(fp_lte_status_t *out);
