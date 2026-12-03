#include "fp_telemetry.h"

#include <inttypes.h>
#include <math.h>
#include <string.h>

#include "esp_check.h"
#include "esp_log.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "nvs.h"

#include "fp_ble.h"
#include "demo_route_gen.h"
#include "fp_config_gen.h"
#include "fp_gps.h"
#include "fp_io.h"
#include "fp_motion.h"
#include "fp_outbox.h"
#include "trip_fsm.h"

static const char *TAG = "fp_telemetry";

#define NVS_NAMESPACE "fp_trip"
#define NVS_KEY_TRIP_SEQ "trip_seq"

static portMUX_TYPE s_lock = portMUX_INITIALIZER_UNLOCKED;
static trip_fsm_t s_trip;
static volatile uint32_t s_period_ms = FP_CFG_DEVICE_SUMMARY_PERIOD_MS;
static bool s_dip_ignition, s_cmd_ignition, s_ignition; /* guarded by s_lock */
static volatile bool s_have_offset;
static volatile int64_t s_offset_ms;

static uint64_t uptime_ms(void)
{
    return (uint64_t)(esp_timer_get_time() / 1000);
}

/* DEMO (DIP-2): a London street loop instead of the receiver (spec §6.6) —
 * the same OSRM street data as the virtual fleet (demo_route_gen.h,
 * generated from config/codegen/codegen.yaml); the bench is at a home, so its
 * real position never reaches a public dashboard. The vehicle moves while the
 * ignition is on; speed oscillates between the configured limits and drops
 * to the corner speed before sharp bends. State advances on every call. */
static struct {
    bool started;
    int64_t last_us;
    int seg;        /* the route segment from point seg to seg + 1 */
    double along_m; /* metres into it */
} s_demo;

#define DEG_PER_M_LAT (1.0 / 111320.0)

static void route_point(int i, double *lat, double *lon)
{
    i %= FP_DEMO_ROUTE_LEN;
    *lat = FP_DEMO_ROUTE[i][0] / 1e6;
    *lon = FP_DEMO_ROUTE[i][1] / 1e6;
}

/* Length (m) and bearing (deg) of segment i (local flat-earth approximation). */
static void route_segment(int i, double *len_m, double *bearing_deg)
{
    double la0, lo0, la1, lo1;
    route_point(i, &la0, &lo0);
    route_point(i + 1, &la1, &lo1);
    double dy = (la1 - la0) / DEG_PER_M_LAT;
    double dx = (lo1 - lo0) / DEG_PER_M_LAT * cos((la0 + la1) / 2 * M_PI / 180.0);
    *len_m = hypot(dx, dy);
    *bearing_deg = fmod(atan2(dx, dy) * 180.0 / M_PI + 360.0, 360.0);
}

static bool demo_fix(fleetpulse_v1_GpsFix *out)
{
    const double vmin = FP_CFG_DEVICE_GPS_DEMO_TRACK_SPEED_MIN_MPS, vmax = FP_CFG_DEVICE_GPS_DEMO_TRACK_SPEED_MAX_MPS;
    int64_t now = esp_timer_get_time();
    double phase = 2.0 * M_PI * (double)(now / 1000 % FP_CFG_DEVICE_GPS_DEMO_TRACK_SPEED_PERIOD_MS) /
                   FP_CFG_DEVICE_GPS_DEMO_TRACK_SPEED_PERIOD_MS;
    double v = fp_telemetry_ignition() ? vmin + (vmax - vmin) * (0.5 + 0.5 * sin(phase)) : 0.0;

    portENTER_CRITICAL(&s_lock);
    int seg = s_demo.seg;
    double along = s_demo.along_m;
    double dt = s_demo.started ? (double)(now - s_demo.last_us) / 1e6 : 0.0;
    s_demo.started = true;
    s_demo.last_us = now;
    portEXIT_CRITICAL(&s_lock);

    double len, brg, len_next, brg_next;
    route_segment(seg, &len, &brg);
    route_segment(seg + 1, &len_next, &brg_next);
    double turn = fabs(fmod(brg_next - brg + 540.0, 360.0) - 180.0);
    if (v > 0 && turn > FP_CFG_DEVICE_GPS_DEMO_TRACK_CORNER_TURN_DEG &&
        len - along < FP_CFG_DEVICE_GPS_DEMO_TRACK_CORNER_LOOKAHEAD_M) {
        v = fmin(v, FP_CFG_DEVICE_GPS_DEMO_TRACK_CORNER_SPEED_MPS);
    }
    double dist = v * dt;
    for (int guard = 0; guard < FP_DEMO_ROUTE_LEN && dist > 0; guard++) {
        if (along + dist < len) {
            along += dist;
            dist = 0;
        } else {
            dist -= len - along;
            seg = (seg + 1) % FP_DEMO_ROUTE_LEN;
            along = 0;
            route_segment(seg, &len, &brg);
        }
    }
    portENTER_CRITICAL(&s_lock);
    s_demo.seg = seg;
    s_demo.along_m = along;
    portEXIT_CRITICAL(&s_lock);

    double la0, lo0, la1, lo1;
    route_point(seg, &la0, &lo0);
    route_point(seg + 1, &la1, &lo1);
    double t = len > 0 ? along / len : 0.0;
    *out = (fleetpulse_v1_GpsFix){
        .lat = la0 + (la1 - la0) * t,
        .lon = lo0 + (lo1 - lo0) * t,
        .speed_mps = (float)v,
        .heading_deg = (float)brg,
        .satellites = FP_CFG_DEVICE_GPS_DEMO_TRACK_SATELLITES,
        .hdop = FP_CFG_DEVICE_GPS_DEMO_TRACK_HDOP,
        .simulated = true,
    };
    return true;
}

/* The position reported now: the demo track in DEMO, else the latest
 * receiver fix if fresh. */
static bool fresh_fix(fleetpulse_v1_GpsFix *out)
{
    if (fp_io_demo()) {
        return demo_fix(out);
    }
    fp_gps_state_t g;
    if (!fp_gps_get(&g) || !g.fix || esp_timer_get_time() - g.updated_us > FP_CFG_DEVICE_GPS_FIX_MAX_AGE_MS * 1000LL) {
        return false;
    }
    *out = (fleetpulse_v1_GpsFix){
        .lat = g.lat_deg,
        .lon = g.lon_deg,
        .alt_m = g.altitude_m,
        .speed_mps = g.speed_mps,
        .heading_deg = g.heading_deg,
        .satellites = g.satellites,
        .hdop = g.hdop,
    };
    return true;
}

static bool trip_running(fleetpulse_v1_TripState st)
{
    return st == fleetpulse_v1_TripState_IN_TRIP || st == fleetpulse_v1_TripState_STOPPING;
}

fleetpulse_v1_TripState fp_telemetry_trip_state(void)
{
    portENTER_CRITICAL(&s_lock);
    fleetpulse_v1_TripState st = (fleetpulse_v1_TripState)s_trip.state;
    portEXIT_CRITICAL(&s_lock);
    return st;
}

uint32_t fp_telemetry_trip_seq(void)
{
    portENTER_CRITICAL(&s_lock);
    uint32_t seq = s_trip.trip_seq;
    portEXIT_CRITICAL(&s_lock);
    return seq;
}

/* A new event with the common fields filled. */
static fleetpulse_v1_Event event(fleetpulse_v1_EventType type, fleetpulse_v1_Severity severity)
{
    fleetpulse_v1_Event e = fleetpulse_v1_Event_init_zero;
    e.uptime_ms = uptime_ms();
    e.type = type;
    e.severity = severity;
    e.demo_mode = fp_io_demo();
    if (trip_running(fp_telemetry_trip_state())) {
        e.trip_seq = fp_telemetry_trip_seq();
    }
    e.has_gps = fresh_fix(&e.gps);
    return e;
}

static void report(fleetpulse_v1_Event *e, const char *what)
{
    if (fp_outbox_add_event(e) == ESP_OK) {
        ESP_LOGI(TAG, "event #%" PRIu32 " %s", e->seq, what);
    }
}

void fp_telemetry_detection(const det_event_t *d)
{
    static const fleetpulse_v1_EventType TYPES[] = {
        [DET_HARSH_BRAKING] = fleetpulse_v1_EventType_HARSH_BRAKING,
        [DET_HARSH_ACCEL] = fleetpulse_v1_EventType_HARSH_ACCEL,
        [DET_HARSH_CORNERING] = fleetpulse_v1_EventType_HARSH_CORNERING,
        [DET_IMPACT] = fleetpulse_v1_EventType_IMPACT,
    };
    static const fleetpulse_v1_Axis AXES[] = {
        [DET_AXIS_LONG] = fleetpulse_v1_Axis_LONGITUDINAL,
        [DET_AXIS_LAT] = fleetpulse_v1_Axis_LATERAL,
        [DET_AXIS_MAG] = fleetpulse_v1_Axis_MAGNITUDE,
    };
    fleetpulse_v1_Event e = event(TYPES[d->type], d->severity == DET_CRITICAL ? fleetpulse_v1_Severity_CRITICAL
                                                                             : fleetpulse_v1_Severity_WARN);
    e.peak_g = d->peak_g;
    e.duration_ms = d->duration_ms;
    e.axis = AXES[d->axis];
    char what[64];
    snprintf(what, sizeof what, "detection %d, peak %.2f g, %" PRIu32 " ms", (int)e.type, e.peak_g, e.duration_ms);
    report(&e, what);
}

/* Recompute the effective ignition; report a change. */
static void ignition_changed(void)
{
    portENTER_CRITICAL(&s_lock);
    bool now = s_dip_ignition || s_cmd_ignition;
    bool changed = now != s_ignition;
    s_ignition = now;
    portEXIT_CRITICAL(&s_lock);
    if (changed) {
        fleetpulse_v1_Event e = event(now ? fleetpulse_v1_EventType_IGNITION_ON : fleetpulse_v1_EventType_IGNITION_OFF,
                                      fleetpulse_v1_Severity_INFO);
        report(&e, now ? "IGNITION_ON" : "IGNITION_OFF");
    }
}

void fp_telemetry_dip_ignition(bool on)
{
    portENTER_CRITICAL(&s_lock);
    s_dip_ignition = on;
    s_cmd_ignition = false; /* the switch takes over */
    portEXIT_CRITICAL(&s_lock);
    ignition_changed();
}

esp_err_t fp_telemetry_command_ignition(bool on)
{
    portENTER_CRITICAL(&s_lock);
    bool dip = s_dip_ignition;
    if (!dip) {
        s_cmd_ignition = on;
    }
    portEXIT_CRITICAL(&s_lock);
    if (dip) {
        return ESP_ERR_INVALID_STATE;
    }
    ignition_changed();
    return ESP_OK;
}

bool fp_telemetry_ignition(void)
{
    portENTER_CRITICAL(&s_lock);
    bool on = s_ignition;
    portEXIT_CRITICAL(&s_lock);
    return on;
}

esp_err_t fp_telemetry_inject(fleetpulse_v1_EventType type)
{
    if (!fp_io_demo()) {
        return ESP_ERR_INVALID_STATE;
    }
    float peak;
    fleetpulse_v1_Axis axis = fleetpulse_v1_Axis_LONGITUDINAL;
    switch (type) {
    case fleetpulse_v1_EventType_HARSH_BRAKING: peak = FP_CFG_DEVICE_DETECTOR_HARSH_BRAKING_ENTER_G; break;
    case fleetpulse_v1_EventType_HARSH_ACCEL: peak = FP_CFG_DEVICE_DETECTOR_HARSH_ACCEL_ENTER_G; break;
    case fleetpulse_v1_EventType_HARSH_CORNERING:
        peak = FP_CFG_DEVICE_DETECTOR_HARSH_CORNERING_ENTER_G;
        axis = fleetpulse_v1_Axis_LATERAL;
        break;
    case fleetpulse_v1_EventType_IMPACT:
        peak = FP_CFG_DEVICE_DETECTOR_IMPACT_G;
        axis = fleetpulse_v1_Axis_MAGNITUDE;
        break;
    default: return ESP_ERR_INVALID_ARG;
    }
    fleetpulse_v1_Event e = event(type, type == fleetpulse_v1_EventType_IMPACT ? fleetpulse_v1_Severity_CRITICAL
                                                                              : fleetpulse_v1_Severity_WARN);
    e.peak_g = peak;
    e.axis = axis;
    e.injected = true;
    report(&e, "injected");
    return ESP_OK;
}

void fp_telemetry_time_sync(uint64_t epoch_ms)
{
    s_offset_ms = (int64_t)epoch_ms - (int64_t)uptime_ms();
    s_have_offset = true;
}

bool fp_telemetry_clock_offset(int64_t *offset_ms)
{
    *offset_ms = s_offset_ms;
    return s_have_offset;
}

void fp_telemetry_calibration(calib_result_t result)
{
    fleetpulse_v1_Event e = event(result == CALIB_OK ? fleetpulse_v1_EventType_CALIBRATED
                                                     : fleetpulse_v1_EventType_CALIBRATION_FAILED,
                                  result == CALIB_OK ? fleetpulse_v1_Severity_INFO : fleetpulse_v1_Severity_WARN);
    report(&e, result == CALIB_OK ? "CALIBRATED" : "CALIBRATION_FAILED");
}

esp_err_t fp_telemetry_set_summary_period(uint32_t period_ms)
{
    if (period_ms < FP_CFG_DEVICE_SUMMARY_PERIOD_MIN_MS || period_ms > FP_CFG_DEVICE_SUMMARY_PERIOD_MAX_MS) {
        return ESP_ERR_INVALID_ARG;
    }
    s_period_ms = period_ms;
    return ESP_OK;
}

static void save_trip_seq(uint32_t seq)
{
    nvs_handle_t h;
    if (nvs_open(NVS_NAMESPACE, NVS_READWRITE, &h) == ESP_OK) {
        if (nvs_set_u32(h, NVS_KEY_TRIP_SEQ, seq) != ESP_OK || nvs_commit(h) != ESP_OK) {
            ESP_LOGE(TAG, "trip_seq %" PRIu32 " not saved", seq);
        }
        nvs_close(h);
    }
}

static uint32_t load_trip_seq(void)
{
    nvs_handle_t h;
    uint32_t seq = 0;
    if (nvs_open(NVS_NAMESPACE, NVS_READONLY, &h) == ESP_OK) {
        nvs_get_u32(h, NVS_KEY_TRIP_SEQ, &seq);
        nvs_close(h);
    }
    return seq;
}

static void trip_task(void *arg)
{
    (void)arg;
    const trip_motion_config_t motion = {
        FP_CFG_DEVICE_MOTION_WINDOW_MS, FP_CFG_DEVICE_MOTION_MOVING_RMS_G, FP_CFG_DEVICE_MOTION_MOVING_SPEED_MPS,
        FP_CFG_DEVICE_MOTION_STATIONARY_RMS_G, FP_CFG_DEVICE_MOTION_STATIONARY_SPEED_MPS};
    TickType_t wake = xTaskGetTickCount();
    for (;;) {
        vTaskDelayUntil(&wake, pdMS_TO_TICKS(FP_CFG_DEVICE_TRIP_TICK_MS));
        fleetpulse_v1_GpsFix fix;
        bool has_speed = fresh_fix(&fix);
        trip_motion_t m = trip_classify(&motion, fp_motion_rms_g(), has_speed, fix.speed_mps);
        portENTER_CRITICAL(&s_lock);
        trip_action_t a = trip_update(&s_trip, (uint32_t)uptime_ms(), s_ignition, m, fp_io_demo());
        portEXIT_CRITICAL(&s_lock);
        fp_io_led_set_in_trip(trip_running(fp_telemetry_trip_state()));

        if (a.kind == TRIP_STARTED) {
            save_trip_seq(a.trip_seq);
            fleetpulse_v1_Event e = event(fleetpulse_v1_EventType_TRIP_START, fleetpulse_v1_Severity_INFO);
            e.trip_seq = a.trip_seq;
            report(&e, "TRIP_START");
        } else if (a.kind == TRIP_ENDED) {
            fleetpulse_v1_Event e = event(fleetpulse_v1_EventType_TRIP_END, fleetpulse_v1_Severity_INFO);
            e.trip_seq = a.trip_seq;
            strncpy(e.reason, a.reason == TRIP_END_TIMEOUT ? "TIMEOUT" : "IGNITION_OFF", sizeof e.reason - 1);
            report(&e, "TRIP_END");
            fp_outbox_persist(); /* spec §6.10: counters saved at TRIP_END */
        }
    }
}

static void summary_task(void *arg)
{
    (void)arg;
    uint32_t count = 0;
    uint64_t window_start = uptime_ms();
    for (;;) {
        fleetpulse_v1_TripState st = fp_telemetry_trip_state();
        uint32_t period = st == fleetpulse_v1_TripState_IDLE ? FP_CFG_DEVICE_SUMMARY_IDLE_PERIOD_MS : s_period_ms;
        vTaskDelay(pdMS_TO_TICKS(period));

        fp_motion_window_t w;
        fp_motion_take_window(&w);
        fleetpulse_v1_OutboxStatus ob;
        fp_outbox_status(&ob);
        uint64_t now = uptime_ms();
        st = fp_telemetry_trip_state();
        fleetpulse_v1_Summary s = fleetpulse_v1_Summary_init_zero;
        s.uptime_ms = now;
        s.window_ms = (uint32_t)(now - window_start);
        s.a_long_mean = w.a_long_mean;
        s.a_long_min = w.a_long_min;
        s.a_long_max = w.a_long_max;
        s.a_lat_mean = w.a_lat_mean;
        s.a_lat_min = w.a_lat_min;
        s.a_lat_max = w.a_lat_max;
        s.a_peak = w.a_peak;
        s.yaw_rate_dps = w.yaw_rate_dps;
        s.samples = w.samples;
        s.has_gps = fresh_fix(&s.gps);
        s.ignition = fp_telemetry_ignition();
        s.trip_state = st;
        s.trip_seq = trip_running(st) ? fp_telemetry_trip_seq() : 0;
        s.calibrated = fp_motion_calibrated();
        s.demo_mode = fp_io_demo();
        s.outbox_pending = ob.events_pending + ob.summaries_pending;
        s.has_vehicle = fp_ble_adapter_vehicle(&s.vehicle);
        window_start = now;
        if (fp_outbox_add_summary(&s) == ESP_OK && ++count % FP_CFG_DEVICE_SUMMARY_LOG_EVERY == 0) {
            ESP_LOGI(TAG, "summary #%" PRIu32 ": %" PRIu32 " samples, a_long %.2f..%.2f, a_lat %.2f..%.2f, peak %.2f g, "
                          "trip %d, gps %s, pending %" PRIu32,
                     s.seq, s.samples, s.a_long_min, s.a_long_max, s.a_lat_min, s.a_lat_max, s.a_peak, (int)st,
                     s.has_gps ? "fix" : "none", s.outbox_pending);
            if (s.has_vehicle) {
                ESP_LOGI(TAG, "summary #%" PRIu32 " vehicle: rpm %.0f, %.1f km/h, odometer %.1f km, bus %" PRIu32
                              " frames/s",
                         s.seq, s.vehicle.engine_rpm, s.vehicle.speed_kmh, s.vehicle.odometer_km,
                         s.vehicle.frames_per_s);
            } else {
                ESP_LOGI(TAG, "summary #%" PRIu32 " vehicle: no adapter data", s.seq);
            }
        }
    }
}

esp_err_t fp_telemetry_start(void)
{
    const trip_config_t cfg = {FP_CFG_DEVICE_TRIP_STOP_TIMEOUT_MS, FP_CFG_DEVICE_TRIP_STOP_TIMEOUT_DEMO_MS,
                               FP_CFG_DEVICE_TRIP_STATIONARY_TIMEOUT_MS, FP_CFG_DEVICE_TRIP_STATIONARY_TIMEOUT_DEMO_MS};
    trip_init(&s_trip, &cfg, load_trip_seq());

    fleetpulse_v1_Event boot = event(fleetpulse_v1_EventType_DEVICE_BOOT, fleetpulse_v1_Severity_INFO);
    report(&boot, "DEVICE_BOOT");

    BaseType_t ok = xTaskCreatePinnedToCore(trip_task, "trip", FP_CFG_DEVICE_TASKS_TRIP_STACK_BYTES, NULL,
                                            FP_CFG_DEVICE_TASKS_TRIP_PRIORITY, NULL, FP_CFG_DEVICE_TASKS_TRIP_CORE);
    ESP_RETURN_ON_FALSE(ok == pdPASS, ESP_ERR_NO_MEM, TAG, "trip_task");
    ok = xTaskCreatePinnedToCore(summary_task, "summary", FP_CFG_DEVICE_TASKS_SUMMARY_STACK_BYTES, NULL,
                                 FP_CFG_DEVICE_TASKS_SUMMARY_PRIORITY, NULL, FP_CFG_DEVICE_TASKS_SUMMARY_CORE);
    ESP_RETURN_ON_FALSE(ok == pdPASS, ESP_ERR_NO_MEM, TAG, "summary_task");
    return ESP_OK;
}
