/*
 * NMEA 0183 sentence parser: RMC and GGA from any GNSS talker (GP, GN, GL,
 * GA, GB). Pure C, no platform dependencies: host-tested (host_test/).
 */
#pragma once

#include <stdbool.h>
#include <stdint.h>

typedef enum {
    NMEA_OK = 0,
    NMEA_BAD_CHECKSUM,
    NMEA_MALFORMED,
    NMEA_UNSUPPORTED, /* valid sentence of a type or talker we do not use */
} nmea_result_t;

typedef struct {
    bool has_time, has_date;
    uint8_t hour, minute, second;
    uint16_t millis;
    uint8_t day, month;
    uint16_t year;
} nmea_utc_t;

typedef struct {
    nmea_utc_t utc;
    bool valid;          /* status A */
    bool has_position;
    double lat_deg, lon_deg;
    bool has_speed, has_course;
    float speed_mps, course_deg;
} nmea_rmc_t;

typedef struct {
    nmea_utc_t utc;
    uint8_t quality;     /* 0 = no fix */
    uint8_t satellites;
    bool has_position, has_hdop, has_altitude;
    double lat_deg, lon_deg;
    float hdop, altitude_m;
} nmea_gga_t;

typedef enum { NMEA_RMC, NMEA_GGA } nmea_type_t;

typedef struct {
    nmea_type_t type;
    union {
        nmea_rmc_t rmc;
        nmea_gga_t gga;
    };
} nmea_sentence_t;

/* line: one sentence without CR/LF, starting with '$'. */
nmea_result_t nmea_parse(const char *line, nmea_sentence_t *out);

/* Milliseconds since the Unix epoch; false without both date and time. */
bool nmea_utc_to_epoch_ms(const nmea_utc_t *utc, int64_t *epoch_ms);
