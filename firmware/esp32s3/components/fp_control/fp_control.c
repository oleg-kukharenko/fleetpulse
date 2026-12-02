#include "fp_control.h"

#include <stdio.h>
#include <string.h>

#include "esp_app_desc.h"
#include "esp_mac.h"
#include "esp_timer.h"

#include "fp_ble.h"
#include "fp_config_gen.h"
#include "fp_gps.h"
#include "fp_io.h"
#include "fp_motion.h"
#include "fp_outbox.h"
#include "fp_telemetry.h"

static void refuse(fleetpulse_v1_CommandResult *r, fleetpulse_v1_CommandError code, const char *why)
{
    r->ok = false;
    r->error_code = code;
    strncpy(r->message, why, sizeof r->message - 1);
}

void fp_control_command(const fleetpulse_v1_Command *c, fleetpulse_v1_CommandResult *r, void *ctx)
{
    (void)ctx;
    r->ok = true;
    switch (c->type) {
    case fleetpulse_v1_CommandType_CMD_TIME_SYNC:
        fp_telemetry_time_sync(c->epoch_ms);
        break;
    case fleetpulse_v1_CommandType_CMD_ACK:
        fp_outbox_ack(c->events_up_to, c->summaries_up_to);
        fp_ble_outbox_changed();
        break;
    case fleetpulse_v1_CommandType_CMD_CALIBRATE_LEVEL:
        fp_motion_calibrate_level(); /* the result follows as a CALIBRATED / CALIBRATION_FAILED event */
        break;
    case fleetpulse_v1_CommandType_CMD_CALIBRATE_FORWARD:
        if (fp_motion_set_forward_axis(c->axis) != CALIB_OK) {
            refuse(r, fleetpulse_v1_CommandError_INVALID_ARGUMENT, "axis: +X, -X, +Y, -Y, horizontal");
        }
        break;
    case fleetpulse_v1_CommandType_CMD_IGNITION_ON:
    case fleetpulse_v1_CommandType_CMD_IGNITION_OFF:
        if (fp_telemetry_command_ignition(c->type == fleetpulse_v1_CommandType_CMD_IGNITION_ON) != ESP_OK) {
            refuse(r, fleetpulse_v1_CommandError_NOT_ALLOWED, "DIP-1 is ON: the switch has priority");
        }
        break;
    case fleetpulse_v1_CommandType_CMD_INJECT_EVENT: {
        esp_err_t err = fp_telemetry_inject(c->event_type);
        if (err == ESP_ERR_INVALID_STATE) {
            refuse(r, fleetpulse_v1_CommandError_NOT_ALLOWED, "demo mode only (DIP-2)");
        } else if (err != ESP_OK) {
            refuse(r, fleetpulse_v1_CommandError_INVALID_ARGUMENT, "harsh event or IMPACT only");
        }
        break;
    }
    case fleetpulse_v1_CommandType_CMD_SET_SUMMARY_PERIOD:
        if (fp_telemetry_set_summary_period(c->period_ms) != ESP_OK) {
            char why[48];
            snprintf(why, sizeof why, "period %d..%d ms", FP_CFG_DEVICE_SUMMARY_PERIOD_MIN_MS,
                     FP_CFG_DEVICE_SUMMARY_PERIOD_MAX_MS);
            refuse(r, fleetpulse_v1_CommandError_INVALID_ARGUMENT, why);
        }
        break;
    case fleetpulse_v1_CommandType_CMD_SET_VEHICLE_BUS: {
        esp_err_t err = fp_ble_adapter_set_bus(c->vehicle_bus);
        if (err == ESP_ERR_INVALID_ARG) {
            refuse(r, fleetpulse_v1_CommandError_INVALID_ARGUMENT, "vehicle_bus: J1939 or OBD2");
        } else if (err == ESP_ERR_INVALID_STATE) {
            refuse(r, fleetpulse_v1_CommandError_NOT_ALLOWED, "no bus adapter linked");
        } else if (err != ESP_OK) {
            refuse(r, fleetpulse_v1_CommandError_NOT_ALLOWED, "adapter write failed");
        }
        break;
    }
    default: /* SET_DRIVER (P1), SET_THRESHOLDS, SET_GPS_RATE (P2) */
        refuse(r, fleetpulse_v1_CommandError_UNSUPPORTED, "not in this firmware");
        break;
    }
}

void fp_control_device_info(fleetpulse_v1_DeviceInfo *out, void *ctx)
{
    (void)ctx;
    uint8_t mac[6] = {0};
    esp_efuse_mac_get_default(mac);
    snprintf(out->device_id, sizeof out->device_id, "%s%02x%02x%02x%02x%02x%02x", FP_CFG_DEVICE_IDENTITY_DEVICE_ID_PREFIX,
             mac[0], mac[1], mac[2], mac[3], mac[4], mac[5]);
    const esp_app_desc_t *app = esp_app_get_description();
    strncpy(out->firmware_version, app->version, sizeof out->firmware_version - 1);
    /* __DATE__ is 11 characters ("Dec  1 2026"), __TIME__ 8 ("02:40:11") */
    snprintf(out->build_date, sizeof out->build_date, "%.11s %.8s", app->date, app->time);
    out->calibrated = fp_motion_calibrated();
    fp_motion_forward_axis(out->forward_axis);
    out->seq_epoch = fp_outbox_seq_epoch();
    out->boot_id = fp_outbox_boot_id();
    out->uptime_ms = (uint64_t)(esp_timer_get_time() / 1000);
    out->demo_mode = fp_io_demo();
    fp_gps_state_t g;
    out->gps_fix = fp_gps_get(&g) && g.fix;
}
