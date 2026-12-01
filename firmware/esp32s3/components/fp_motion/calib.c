#include "calib.h"

#include <math.h>
#include <string.h>

/* Forward must keep this much length after projection on the level plane:
 * cos 80° — an axis within 10° of vertical cannot define "forward". */
#define MIN_HORIZONTAL_COMPONENT 0.17f

calib_result_t calib_level(const float (*samples)[3], size_t n, const calib_level_cfg_t *cfg, float up[3])
{
    if (n < 2) {
        return CALIB_MOVING;
    }
    double mean[3] = {0}, m2[3] = {0};
    for (size_t i = 0; i < n; i++) { /* Welford */
        for (int k = 0; k < 3; k++) {
            double d = samples[i][k] - mean[k];
            mean[k] += d / (double)(i + 1);
            m2[k] += d * (samples[i][k] - mean[k]);
        }
    }
    for (int k = 0; k < 3; k++) {
        if (sqrt(m2[k] / (double)(n - 1)) > cfg->axis_std_max_g) {
            return CALIB_MOVING;
        }
    }
    double norm = sqrt(mean[0] * mean[0] + mean[1] * mean[1] + mean[2] * mean[2]);
    if (fabs(norm - 1.0) > cfg->gravity_tolerance_g) {
        return CALIB_NOT_1G;
    }
    for (int k = 0; k < 3; k++) {
        up[k] = (float)(mean[k] / norm);
    }
    return CALIB_OK;
}

calib_result_t calib_forward_axis(const char *name, float fwd[3])
{
    static const struct {
        const char *name;
        float v[3];
    } axes[] = {{"+X", {1, 0, 0}}, {"-X", {-1, 0, 0}}, {"+Y", {0, 1, 0}}, {"-Y", {0, -1, 0}}};
    for (size_t i = 0; i < sizeof axes / sizeof axes[0]; i++) {
        if (strcmp(name, axes[i].name) == 0) {
            memcpy(fwd, axes[i].v, sizeof axes[i].v);
            return CALIB_OK;
        }
    }
    return CALIB_BAD_FORWARD;
}

calib_result_t calib_rotation(const float up[3], const float fwd[3], float R[3][3])
{
    float d = fwd[0] * up[0] + fwd[1] * up[1] + fwd[2] * up[2];
    float x[3] = {fwd[0] - d * up[0], fwd[1] - d * up[1], fwd[2] - d * up[2]};
    float len = sqrtf(x[0] * x[0] + x[1] * x[1] + x[2] * x[2]);
    if (len < MIN_HORIZONTAL_COMPONENT) {
        return CALIB_BAD_FORWARD;
    }
    for (int k = 0; k < 3; k++) {
        x[k] /= len;
    }
    const float *z = up;
    float y[3] = {z[1] * x[2] - z[2] * x[1], z[2] * x[0] - z[0] * x[2], z[0] * x[1] - z[1] * x[0]};
    for (int k = 0; k < 3; k++) {
        R[0][k] = x[k];
        R[1][k] = y[k];
        R[2][k] = z[k];
    }
    return CALIB_OK;
}
