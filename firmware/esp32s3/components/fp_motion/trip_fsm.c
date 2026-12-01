#include "trip_fsm.h"

trip_motion_t trip_classify(const trip_motion_config_t *cfg, float rms_g, bool has_speed, float speed_mps)
{
    if (rms_g > cfg->moving_rms_g || (has_speed && speed_mps > cfg->moving_speed_mps)) {
        return MOTION_MOVING;
    }
    if (rms_g < cfg->stationary_rms_g && (!has_speed || speed_mps < cfg->stationary_speed_mps)) {
        return MOTION_STATIONARY;
    }
    return MOTION_UNKNOWN;
}

void trip_init(trip_fsm_t *f, const trip_config_t *cfg, uint32_t last_trip_seq)
{
    *f = (trip_fsm_t){.cfg = *cfg, .state = TRIP_IDLE, .trip_seq = last_trip_seq};
}

static uint32_t stationary_for(trip_fsm_t *f, uint32_t t_ms, trip_motion_t motion)
{
    if (motion != MOTION_STATIONARY) {
        f->stationary = false;
        return 0;
    }
    if (!f->stationary) {
        f->stationary = true;
        f->stationary_since_ms = t_ms;
    }
    return t_ms - f->stationary_since_ms;
}

trip_action_t trip_update(trip_fsm_t *f, uint32_t t_ms, bool ignition, trip_motion_t motion, bool demo)
{
    trip_action_t a = {.kind = TRIP_NO_ACTION, .trip_seq = f->trip_seq};
    uint32_t still = stationary_for(f, t_ms, motion);
    uint32_t stop_timeout = demo ? f->cfg.stop_timeout_demo_ms : f->cfg.stop_timeout_ms;
    uint32_t idle_timeout = demo ? f->cfg.stationary_timeout_demo_ms : f->cfg.stationary_timeout_ms;

    switch (f->state) {
    case TRIP_IDLE:
        if (ignition) {
            f->state = TRIP_ARMED;
        }
        break;
    case TRIP_ARMED:
        if (!ignition) {
            f->state = TRIP_IDLE;
        } else if (motion == MOTION_MOVING) {
            f->state = TRIP_IN_TRIP;
            a = (trip_action_t){.kind = TRIP_STARTED, .trip_seq = ++f->trip_seq};
        }
        break;
    case TRIP_IN_TRIP:
        if (!ignition) {
            f->state = TRIP_STOPPING;
        } else if (still >= idle_timeout) {
            f->state = TRIP_ARMED;
            f->stationary = false;
            a = (trip_action_t){.kind = TRIP_ENDED, .trip_seq = f->trip_seq, .reason = TRIP_END_TIMEOUT};
        }
        break;
    case TRIP_STOPPING:
        if (ignition) {
            f->state = TRIP_IN_TRIP; /* stalled and restarted: the same trip */
        } else if (still >= stop_timeout) {
            f->state = TRIP_IDLE;
            f->stationary = false;
            a = (trip_action_t){.kind = TRIP_ENDED, .trip_seq = f->trip_seq, .reason = TRIP_END_IGNITION_OFF};
        }
        break;
    }
    return a;
}
