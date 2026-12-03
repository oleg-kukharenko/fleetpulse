/*
 * Mounting calibration (spec §6.4): the rotation R from the device frame to the
 * vehicle frame (X forward, Y left, Z up). Pure C, host-tested.
 *
 * At rest an accelerometer reads the specific force, +1 g pointing up; the
 * spec's g_dev is the gravity vector, i.e. minus that reading, so
 * Z_v = -g_dev/|g_dev| = mean reading / |mean reading|.
 */
#pragma once

#include <stddef.h>

typedef enum {
    CALIB_OK = 0,
    CALIB_MOVING,      /* std of an axis above the limit */
    CALIB_NOT_1G,      /* | |mean| - 1 g | above the tolerance */
    CALIB_BAD_FORWARD, /* unknown axis name, or the axis is (nearly) vertical */
} calib_result_t;

typedef struct {
    float axis_std_max_g;
    float gravity_tolerance_g;
} calib_level_cfg_t;

/* Level step: samples[n][3] in g taken at rest -> unit "up" in device frame. */
calib_result_t calib_level(const float (*samples)[3], size_t n, const calib_level_cfg_t *cfg, float up[3]);

/* Forward axis by name: "+X", "-X", "+Y", "-Y" (device frame). */
calib_result_t calib_forward_axis(const char *name, float fwd[3]);

/* R rows = X_v, Y_v = Z_v x X_v, Z_v: a_vehicle = R * a_device. */
calib_result_t calib_rotation(const float up[3], const float fwd[3], float R[3][3]);
