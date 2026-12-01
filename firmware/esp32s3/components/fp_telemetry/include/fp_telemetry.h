/*
 * fp_telemetry — what the module reports (ТЗ §6.8, §6.9): trip_task runs the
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
void fp_telemetry_ignition(bool on);
void fp_telemetry_calibration(calib_result_t result);

fleetpulse_v1_TripState fp_telemetry_trip_state(void);
uint32_t fp_telemetry_trip_seq(void);

/* Summary window in a trip state (ТЗ §6.9); IDLE uses summary.idle_period_ms. */
esp_err_t fp_telemetry_set_summary_period(uint32_t period_ms);
