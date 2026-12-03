/*
 * fp_control — the application side of the GATT service: commands from the
 * phone (spec §6.12) and the DeviceInfo the phone reads (spec §6.13).
 */
#pragma once

#include "fleetpulse/v1/fleetpulse.pb.h"

/* fp_ble_callbacks_t.on_command */
void fp_control_command(const fleetpulse_v1_Command *cmd, fleetpulse_v1_CommandResult *result, void *ctx);

/* fp_ble_callbacks_t.device_info */
void fp_control_device_info(fleetpulse_v1_DeviceInfo *out, void *ctx);
