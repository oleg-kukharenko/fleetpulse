/*
 * fp_lte — the second uplink (ТЗ R16): SIM7600E HAT on UART2. The modem is
 * powered on (PWRKEY pulse; the firmware finds which control line is PWR),
 * identified and monitored with AT commands: SIM, signal, registration,
 * operator. Pins and timings: config/device.yaml gpio.lte_*, lte.
 */
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "esp_err.h"

typedef struct {
    bool answering;       /* the modem answers AT */
    int pwrkey_gpio;      /* the line that powered it on; -1: was already on / unknown */
    char model[24];       /* ATI / AT+CGMM */
    char revision[32];    /* AT+CGMR */
    char imei[20];        /* AT+CGSN */
    char sim[24];         /* AT+CPIN?: READY | SIM PIN | not inserted ... */
    int rssi_dbm;         /* AT+CSQ; 0: unknown */
    bool registered;      /* AT+CREG? / CEREG?: home or roaming */
    char operator_name[24];
    char access_tech[12]; /* AT+COPS?: LTE / WCDMA / GSM */
} fp_lte_status_t;

esp_err_t fp_lte_start(void);
void fp_lte_status(fp_lte_status_t *out);
