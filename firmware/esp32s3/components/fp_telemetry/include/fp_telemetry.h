/*
 * fp_telemetry — what the module reports (spec §6.8, §6.9): trip_task runs the
 * trip state machine, summary_task emits a Summary every window, and the
 * device's facts (detections, ignition, calibration, boot) become Events.
 * Everything goes to fp_outbox.
 */
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "calib.h"
#include "detector.h"
#include "esp_err.h"
#include "fleetpulse/v1/fleetpulse.pb.h"

/* Start trip_task and summary_task; report DEVICE_BOOT. fp_outbox first. */
esp_err_t fp_telemetry_start(void);

void fp_telemetry_detection(const det_event_t *event);
void fp_telemetry_calibration(calib_result_t result);

/* Ignition (spec §6.7): effective = DIP-1 || command fallback. The command is
 * accepted only while DIP-1 is OFF (ESP_ERR_INVALID_STATE otherwise); a DIP
 * change cancels it. IGNITION_ON/OFF are reported on effective changes. */
void fp_telemetry_dip_ignition(bool on);
esp_err_t fp_telemetry_command_ignition(bool on);
bool fp_telemetry_ignition(void);

/* Demo only (ESP_ERR_INVALID_STATE otherwise): an event with injected = true. */
esp_err_t fp_telemetry_inject(fleetpulse_v1_EventType type);

/* CMD_TIME_SYNC: offset epoch - uptime of this boot. */
void fp_telemetry_time_sync(uint64_t epoch_ms);
bool fp_telemetry_clock_offset(int64_t *offset_ms);

fleetpulse_v1_TripState fp_telemetry_trip_state(void);
uint32_t fp_telemetry_trip_seq(void);

/* Summary window in a trip state (spec §6.9); IDLE uses summary.idle_period_ms. */
esp_err_t fp_telemetry_set_summary_period(uint32_t period_ms);
