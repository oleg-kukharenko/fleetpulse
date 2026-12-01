#include "detector.h"

#include <math.h>
#include <string.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

/* 2nd-order Butterworth low-pass, bilinear transform with pre-warping. */
static void biquad_lowpass(det_biquad_t *f, float fc, float fs)
{
    const double q = M_SQRT1_2;
    double k = tan(M_PI * fc / fs);
    double norm = 1.0 / (1.0 + k / q + k * k);
    f->b0 = (float)(k * k * norm);
    f->b1 = 2.0f * f->b0;
    f->b2 = f->b0;
    f->a1 = (float)(2.0 * (k * k - 1.0) * norm);
    f->a2 = (float)((1.0 - k / q + k * k) * norm);
    f->z1 = f->z2 = 0.0f;
}

static float biquad_step(det_biquad_t *f, float x) /* transposed direct form II */
{
    float y = f->b0 * x + f->z1;
    f->z1 = f->b1 * x - f->a1 * y + f->z2;
    f->z2 = f->b2 * x - f->a2 * y;
    return y;
}

void det_init(detector_t *d, const det_config_t *cfg)
{
    memset(d, 0, sizeof *d);
    d->cfg = *cfg;
    biquad_lowpass(&d->lpf_long, cfg->lpf_cutoff_hz, cfg->sample_rate_hz);
    biquad_lowpass(&d->lpf_lat, cfg->lpf_cutoff_hz, cfg->sample_rate_hz);
    float dt = 1.0f / cfg->sample_rate_hz;
    float rc = 1.0f / (2.0f * (float)M_PI * cfg->gravity_tracker_hz);
    d->gravity_alpha = dt / (rc + dt);
}

void det_set_rotation(detector_t *d, const float R[3][3])
{
    memcpy(d->R, R, sizeof d->R);
    d->calibrated = true;
    d->longi = d->lat = (det_episode_t){0};
}

void det_clear_rotation(detector_t *d)
{
    d->calibrated = false;
    d->gravity_init = false;
    d->longi = d->lat = (det_episode_t){0};
}

static bool refractory(const detector_t *d, det_type_t type, uint32_t t_ms)
{
    return d->emitted[type] && t_ms - d->last_emit_ms[type] < d->cfg.refractory_ms;
}

static int emit(detector_t *d, det_type_t type, det_axis_t axis, float peak, float enter, uint32_t duration,
                uint32_t t_ms, det_event_t *out, int room)
{
    if (room <= 0 || refractory(d, type, t_ms)) {
        return 0;
    }
    d->emitted[type] = true;
    d->last_emit_ms[type] = t_ms;
    *out = (det_event_t){
        .type = type,
        .severity = (type == DET_IMPACT || peak >= d->cfg.critical_ratio * enter) ? DET_CRITICAL : DET_WARN,
        .axis = axis,
        .peak_g = peak,
        .duration_ms = duration,
        .t_ms = t_ms,
    };
    return 1;
}

/* Hysteresis episode on one magnitude: returns 1 when a confirmed episode ends. */
static int episode(det_episode_t *e, float mag, bool allowed, const det_threshold_t *th, uint32_t t_ms,
                   uint32_t *duration, float *peak)
{
    if (!e->active) {
        if (allowed && mag > th->enter_g) {
            *e = (det_episode_t){.active = true, .start_ms = t_ms, .peak = mag};
        }
        return 0;
    }
    if (mag > e->peak) {
        e->peak = mag;
    }
    if (!e->confirmed && t_ms - e->start_ms >= th->min_duration_ms) {
        e->confirmed = true;
    }
    if (mag < th->exit_g || !allowed) {
        int done = e->confirmed && mag < th->exit_g;
        *duration = t_ms - e->start_ms;
        *peak = e->peak;
        *e = (det_episode_t){0};
        return done;
    }
    return 0;
}

int det_update(detector_t *d, uint32_t t_ms, const float a_dev[3], det_event_t *out, int max)
{
    int n = 0;
    float a_lin[3];
    if (d->calibrated) {
        for (int r = 0; r < 3; r++) {
            a_lin[r] = d->R[r][0] * a_dev[0] + d->R[r][1] * a_dev[1] + d->R[r][2] * a_dev[2];
        }
        a_lin[2] -= 1.0f;
    } else {
        if (!d->gravity_init) {
            memcpy(d->gravity, a_dev, sizeof d->gravity);
            d->gravity_init = true;
        }
        for (int k = 0; k < 3; k++) {
            d->gravity[k] += d->gravity_alpha * (a_dev[k] - d->gravity[k]);
            a_lin[k] = a_dev[k] - d->gravity[k];
        }
    }
    d->a_lin_norm = sqrtf(a_lin[0] * a_lin[0] + a_lin[1] * a_lin[1] + a_lin[2] * a_lin[2]);
    if (d->a_lin_norm > d->cfg.impact_g) {
        n += emit(d, DET_IMPACT, DET_AXIS_MAG, d->a_lin_norm, d->cfg.impact_g, 0, t_ms, &out[n], max - n);
    }

    d->a_long = biquad_step(&d->lpf_long, a_lin[0]);
    d->a_lat = biquad_step(&d->lpf_lat, a_lin[1]);
    if (!d->calibrated) {
        return n; /* harsh events need the vehicle frame */
    }

    /* Longitudinal: the sign picks braking or acceleration for the episode. */
    const det_threshold_t *lth = &d->cfg.braking;
    if (d->longi.active) {
        lth = d->longi_type == DET_HARSH_BRAKING ? &d->cfg.braking : &d->cfg.accel;
    } else {
        d->longi_type = d->a_long < 0 ? DET_HARSH_BRAKING : DET_HARSH_ACCEL;
        lth = d->longi_type == DET_HARSH_BRAKING ? &d->cfg.braking : &d->cfg.accel;
    }
    float long_mag = d->longi_type == DET_HARSH_BRAKING ? -d->a_long : d->a_long;
    float lat_mag = fabsf(d->a_lat);

    /* Dominant axis when both exceed their entry thresholds. */
    float long_ratio = long_mag / lth->enter_g;
    float lat_ratio = lat_mag / d->cfg.cornering.enter_g;
    bool both = long_ratio > 1.0f && lat_ratio > 1.0f;
    bool long_allowed = !both || long_ratio >= lat_ratio;
    bool lat_allowed = !both || lat_ratio > long_ratio;

    uint32_t duration;
    float peak;
    if (episode(&d->longi, long_mag, long_allowed, lth, t_ms, &duration, &peak)) {
        n += emit(d, d->longi_type, DET_AXIS_LONG, peak, lth->enter_g, duration, t_ms, &out[n], max - n);
    }
    if (episode(&d->lat, lat_mag, lat_allowed, &d->cfg.cornering, t_ms, &duration, &peak)) {
        n += emit(d, DET_HARSH_CORNERING, DET_AXIS_LAT, peak, d->cfg.cornering.enter_g, duration, t_ms, &out[n],
                  max - n);
    }
    return n;
}
