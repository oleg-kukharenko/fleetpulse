/*
 * Trip state machine (spec §6.8). Pure C, host-tested.
 *
 *   IDLE --ignition on--> ARMED --moving--> IN_TRIP (TRIP_START)
 *   ARMED --ignition off--> IDLE
 *   IN_TRIP --ignition off--> STOPPING --ignition on--> IN_TRIP (same trip)
 *   STOPPING --stationary >= stop timeout--> IDLE (TRIP_END IGNITION_OFF)
 *   IN_TRIP --stationary >= stationary timeout--> ARMED (TRIP_END TIMEOUT)
 * Demo mode uses the shorter timeouts.
 */
#pragma once

#include <stdbool.h>
#include <stdint.h>

/* Values equal to fleetpulse.v1.TripState. */
typedef enum { TRIP_IDLE = 1, TRIP_ARMED = 2, TRIP_IN_TRIP = 3, TRIP_STOPPING = 4 } trip_state_t;

typedef enum { MOTION_UNKNOWN, MOTION_MOVING, MOTION_STATIONARY } trip_motion_t;

typedef struct {
    uint32_t window_ms; /* informational: the RMS window */
    float moving_rms_g, moving_speed_mps;
    float stationary_rms_g, stationary_speed_mps;
} trip_motion_config_t;

typedef struct {
    uint32_t stop_timeout_ms, stop_timeout_demo_ms;
    uint32_t stationary_timeout_ms, stationary_timeout_demo_ms;
} trip_config_t;

typedef enum { TRIP_NO_ACTION, TRIP_STARTED, TRIP_ENDED } trip_action_kind_t;
typedef enum { TRIP_END_IGNITION_OFF, TRIP_END_TIMEOUT } trip_end_reason_t;

typedef struct {
    trip_action_kind_t kind;
    uint32_t trip_seq;
    trip_end_reason_t reason; /* TRIP_ENDED */
} trip_action_t;

typedef struct {
    trip_config_t cfg;
    trip_state_t state;
    uint32_t trip_seq;         /* current or last trip */
    bool stationary;
    uint32_t stationary_since_ms;
} trip_fsm_t;

/* Motion class from the RMS of |a_lin| and the GPS speed (has_speed: fix). */
trip_motion_t trip_classify(const trip_motion_config_t *cfg, float rms_g, bool has_speed, float speed_mps);

/* last_trip_seq: the highest trip_seq ever used (persisted by the caller). */
void trip_init(trip_fsm_t *f, const trip_config_t *cfg, uint32_t last_trip_seq);

trip_action_t trip_update(trip_fsm_t *f, uint32_t t_ms, bool ignition, trip_motion_t motion, bool demo);
