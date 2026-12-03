/*
 * Event detector (spec §6.5): vehicle-frame linear acceleration at the IMU
 * rate -> HARSH_BRAKING / HARSH_ACCEL / HARSH_CORNERING / IMPACT. The board
 * decides what happened; the server only rates it. Pure C, host-tested.
 *
 *   a_veh = R * a_dev,  a_lin = a_veh - [0, 0, 1 g]
 *   |a_lin| (unfiltered)        -> IMPACT
 *   Butterworth LPF (2nd order) -> a_long = x, a_lat = y -> harsh thresholds
 *
 * Without a calibration (no R) only IMPACT is detected, on a_dev minus a
 * slowly tracked gravity estimate.
 */
#pragma once

#include <stdbool.h>
#include <stdint.h>

typedef struct {
    float enter_g, exit_g; /* magnitudes; braking uses a_long < -enter */
    uint32_t min_duration_ms;
} det_threshold_t;

typedef struct {
    float sample_rate_hz;
    float lpf_cutoff_hz;
    float gravity_tracker_hz;
    det_threshold_t braking, accel, cornering;
    float impact_g;
    uint32_t refractory_ms; /* per event type */
    float critical_ratio;   /* peak >= ratio * enter -> CRITICAL */
} det_config_t;

typedef enum { DET_HARSH_BRAKING, DET_HARSH_ACCEL, DET_HARSH_CORNERING, DET_IMPACT, DET_TYPE_COUNT } det_type_t;
typedef enum { DET_WARN, DET_CRITICAL } det_severity_t;
typedef enum { DET_AXIS_LONG, DET_AXIS_LAT, DET_AXIS_MAG } det_axis_t;

typedef struct {
    det_type_t type;
    det_severity_t severity;
    det_axis_t axis;
    float peak_g;         /* |peak| over the episode */
    uint32_t duration_ms; /* 0 for IMPACT */
    uint32_t t_ms;        /* time of the decision */
} det_event_t;

typedef struct {
    float b0, b1, b2, a1, a2;
    float z1, z2;
} det_biquad_t;

typedef struct {
    bool active, confirmed;
    uint32_t start_ms;
    float peak;
} det_episode_t;

typedef struct {
    det_config_t cfg;
    bool calibrated;
    float R[3][3];
    float gravity[3];     /* tracker while not calibrated */
    float gravity_alpha;
    bool gravity_init;
    det_biquad_t lpf_long, lpf_lat;
    det_episode_t longi, lat; /* longi: braking or accel by sign */
    det_type_t longi_type;
    uint32_t last_emit_ms[DET_TYPE_COUNT];
    bool emitted[DET_TYPE_COUNT];
    /* outputs of the last sample, for summaries */
    float a_long, a_lat, a_lin_norm;
} detector_t;

void det_init(detector_t *d, const det_config_t *cfg);
void det_set_rotation(detector_t *d, const float R[3][3]);
void det_clear_rotation(detector_t *d);

/* One sample in g; writes up to max events, returns how many. */
int det_update(detector_t *d, uint32_t t_ms, const float a_dev[3], det_event_t *out, int max);
