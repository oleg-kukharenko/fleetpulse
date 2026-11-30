#include "nmea.h"

#include <stdlib.h>
#include <string.h>

#define MAX_FIELDS 24
#define FIELD_LEN 24
#define KNOTS_TO_MPS 0.514444f

/* GNSS talkers: GPS, combined, GLONASS, Galileo, BeiDou. */
static const char *const TALKERS[] = {"GP", "GN", "GL", "GA", "GB"};

static int hexval(char c)
{
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    return -1;
}

/* Split "$..*HH" into fields after checking the checksum. */
static nmea_result_t split(const char *line, char fields[MAX_FIELDS][FIELD_LEN], int *count)
{
    if (line[0] != '$') {
        return NMEA_MALFORMED;
    }
    const char *star = strchr(line, '*');
    if (!star || hexval(star[1]) < 0 || hexval(star[2]) < 0 || star[3] != '\0') {
        return NMEA_MALFORMED;
    }
    uint8_t sum = 0;
    for (const char *p = line + 1; p < star; p++) {
        sum ^= (uint8_t)*p;
    }
    if (sum != (uint8_t)(hexval(star[1]) << 4 | hexval(star[2]))) {
        return NMEA_BAD_CHECKSUM;
    }
    int n = 0, len = 0;
    for (const char *p = line + 1; p <= star; p++) {
        if (*p == ',' || p == star) {
            if (n == MAX_FIELDS) {
                return NMEA_MALFORMED;
            }
            fields[n++][len] = '\0';
            len = 0;
        } else {
            if (len == FIELD_LEN - 1) {
                return NMEA_MALFORMED;
            }
            fields[n][len++] = *p;
        }
    }
    *count = n;
    return NMEA_OK;
}

static bool parse_time(const char *f, nmea_utc_t *utc)
{
    if (strlen(f) < 6) {
        return false;
    }
    for (int i = 0; i < 6; i++) {
        if (f[i] < '0' || f[i] > '9') return false;
    }
    utc->hour = (uint8_t)((f[0] - '0') * 10 + f[1] - '0');
    utc->minute = (uint8_t)((f[2] - '0') * 10 + f[3] - '0');
    utc->second = (uint8_t)((f[4] - '0') * 10 + f[5] - '0');
    utc->millis = f[6] == '.' ? (uint16_t)(strtod(f + 6, NULL) * 1000.0 + 0.5) : 0;
    utc->has_time = utc->hour < 24 && utc->minute < 60 && utc->second < 61;
    return utc->has_time;
}

static bool parse_date(const char *f, nmea_utc_t *utc)
{
    if (strlen(f) != 6) {
        return false;
    }
    for (int i = 0; i < 6; i++) {
        if (f[i] < '0' || f[i] > '9') return false;
    }
    utc->day = (uint8_t)((f[0] - '0') * 10 + f[1] - '0');
    utc->month = (uint8_t)((f[2] - '0') * 10 + f[3] - '0');
    utc->year = (uint16_t)(2000 + (f[4] - '0') * 10 + f[5] - '0');
    utc->has_date = utc->day >= 1 && utc->day <= 31 && utc->month >= 1 && utc->month <= 12;
    return utc->has_date;
}

/* ddmm.mmmm / dddmm.mmmm + hemisphere -> signed degrees. */
static bool parse_coord(const char *value, const char *hemi, int deg_digits, double *out)
{
    if (value[0] == '\0' || hemi[0] == '\0' || (int)strlen(value) < deg_digits + 2) {
        return false;
    }
    char deg[4] = {0};
    memcpy(deg, value, (size_t)deg_digits);
    char *end;
    double minutes = strtod(value + deg_digits, &end);
    if (*end != '\0' || minutes < 0 || minutes >= 60) {
        return false;
    }
    double d = atoi(deg) + minutes / 60.0;
    if (hemi[0] == 'S' || hemi[0] == 'W') {
        d = -d;
    } else if (hemi[0] != 'N' && hemi[0] != 'E') {
        return false;
    }
    *out = d;
    return true;
}

static bool parse_float(const char *f, float *out)
{
    if (f[0] == '\0') {
        return false;
    }
    char *end;
    *out = strtof(f, &end);
    return *end == '\0';
}

static nmea_result_t parse_rmc(char f[MAX_FIELDS][FIELD_LEN], int n, nmea_rmc_t *r)
{
    /* RMC,time,status,lat,N,lon,E,speed_kn,course,date,... */
    if (n < 10) {
        return NMEA_MALFORMED;
    }
    memset(r, 0, sizeof *r);
    parse_time(f[1], &r->utc);
    r->valid = f[2][0] == 'A';
    r->has_position = parse_coord(f[3], f[4], 2, &r->lat_deg) && parse_coord(f[5], f[6], 3, &r->lon_deg);
    float knots;
    if (parse_float(f[7], &knots)) {
        r->has_speed = true;
        r->speed_mps = knots * KNOTS_TO_MPS;
    }
    r->has_course = parse_float(f[8], &r->course_deg);
    parse_date(f[9], &r->utc);
    return NMEA_OK;
}

static nmea_result_t parse_gga(char f[MAX_FIELDS][FIELD_LEN], int n, nmea_gga_t *g)
{
    /* GGA,time,lat,N,lon,E,quality,sats,hdop,alt,M,... */
    if (n < 11) {
        return NMEA_MALFORMED;
    }
    memset(g, 0, sizeof *g);
    parse_time(f[1], &g->utc);
    g->has_position = parse_coord(f[2], f[3], 2, &g->lat_deg) && parse_coord(f[4], f[5], 3, &g->lon_deg);
    g->quality = (uint8_t)atoi(f[6]);
    g->satellites = (uint8_t)atoi(f[7]);
    g->has_hdop = parse_float(f[8], &g->hdop);
    g->has_altitude = parse_float(f[9], &g->altitude_m);
    return NMEA_OK;
}

nmea_result_t nmea_parse(const char *line, nmea_sentence_t *out)
{
    char f[MAX_FIELDS][FIELD_LEN];
    int n = 0;
    nmea_result_t r = split(line, f, &n);
    if (r != NMEA_OK) {
        return r;
    }
    if (f[0][0] == 'P') {
        return NMEA_UNSUPPORTED; /* proprietary ($PUBX, ...): valid, not used */
    }
    if (strlen(f[0]) != 5) {
        return NMEA_MALFORMED;
    }
    bool known_talker = false;
    for (size_t i = 0; i < sizeof TALKERS / sizeof TALKERS[0]; i++) {
        known_talker |= strncmp(f[0], TALKERS[i], 2) == 0;
    }
    if (!known_talker) {
        return NMEA_UNSUPPORTED;
    }
    if (strcmp(f[0] + 2, "RMC") == 0) {
        out->type = NMEA_RMC;
        return parse_rmc(f, n, &out->rmc);
    }
    if (strcmp(f[0] + 2, "GGA") == 0) {
        out->type = NMEA_GGA;
        return parse_gga(f, n, &out->gga);
    }
    return NMEA_UNSUPPORTED;
}

/* Days since 1970-01-01 of a proleptic Gregorian date (H. Hinnant). */
static int64_t days_from_civil(int y, unsigned m, unsigned d)
{
    y -= m <= 2;
    const int64_t era = (y >= 0 ? y : y - 399) / 400;
    const unsigned yoe = (unsigned)(y - era * 400);
    const unsigned doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
    const unsigned doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    return era * 146097 + (int64_t)doe - 719468;
}

bool nmea_utc_to_epoch_ms(const nmea_utc_t *utc, int64_t *epoch_ms)
{
    if (!utc->has_time || !utc->has_date) {
        return false;
    }
    int64_t days = days_from_civil(utc->year, utc->month, utc->day);
    *epoch_ms = ((days * 24 + utc->hour) * 60 + utc->minute) * 60000LL + utc->second * 1000LL + utc->millis;
    return true;
}
