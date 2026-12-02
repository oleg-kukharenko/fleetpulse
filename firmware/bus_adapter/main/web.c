#include "web.h"

#include <inttypes.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "ba_config_gen.h"
#include "ba_vehicle.h"
#include "ble.h"
#include "bus_protocol.h"
#include "esp_app_desc.h"
#include "esp_check.h"
#include "esp_http_server.h"
#include "esp_log.h"
#include "status.h"
#include "wifi.h"

static const char *TAG = "web";

extern const char index_html_start[] asm("_binary_index_html_start");
extern const char index_html_end[] asm("_binary_index_html_end");

// Appends to a fixed buffer; the response is cut (and still valid to send) if it overflows.
typedef struct {
    char *p;
    size_t len, cap;
} buf_t;

static void put(buf_t *b, const char *fmt, ...) __attribute__((format(printf, 2, 3)));
static void put(buf_t *b, const char *fmt, ...) {
    if (b->len >= b->cap) return;
    va_list ap;
    va_start(ap, fmt);
    int n = vsnprintf(b->p + b->len, b->cap - b->len, fmt, ap);
    va_end(ap);
    if (n > 0) b->len += (size_t)n < b->cap - b->len ? (size_t)n : b->cap - b->len - 1;
}

// JSON string: quotes, backslash and control characters escaped.
static void put_str(buf_t *b, const char *s) {
    put(b, "\"");
    for (; *s; s++) {
        unsigned char c = (unsigned char)*s;
        if (c == '"' || c == '\\') put(b, "\\%c", c);
        else if (c < 0x20) put(b, "\\u%04x", c);
        else put(b, "%c", c);
    }
    put(b, "\"");
}

static void put_num(buf_t *b, const char *key, bool has, float v) {
    if (has) put(b, "\"%s\":%.2f,", key, v);
    else put(b, "\"%s\":null,", key);
}

static esp_err_t send_json(httpd_req_t *req, buf_t *b) {
    httpd_resp_set_type(req, "application/json");
    httpd_resp_set_hdr(req, "Cache-Control", "no-store");
    return httpd_resp_send(req, b->p, (ssize_t)b->len);
}

static esp_err_t page(httpd_req_t *req) {
    httpd_resp_set_type(req, "text/html; charset=utf-8");
    return httpd_resp_send(req, index_html_start, index_html_end - index_html_start);
}

static esp_err_t api_status(httpd_req_t *req) {
    enum { CAP = 3072 };
    buf_t b = {.p = malloc(CAP), .cap = CAP};
    ba_status_t *stp = malloc(sizeof *stp);
    if (b.p == NULL || stp == NULL) {
        free(b.p);
        free(stp);
        return httpd_resp_send_500(req);
    }
    status_copy(stp);
    const ba_status_t st = *stp;
    free(stp);
    fleetpulse_v1_VehicleData v;
    status_vehicle(&v);
    ba_wifi_info_t w;
    ba_wifi_info(&w);

    put(&b, "{\"name\":");
    put_str(&b, ba_ble_name());
    put(&b, ",\"firmware\":");
    put_str(&b, esp_app_get_description()->version);
    put(&b, ",\"uptime_s\":%" PRId64 ",\"refresh_ms\":%d,", status_now_ms() / 1000,
        BA_CFG_BUS_ADAPTER_WIFI_HTTP_REFRESH_MS);
    put(&b, "\"selftest\":{\"pass\":%s,\"failed\":%d},", st.selftest_pass ? "true" : "false", st.selftest_failed);
    put(&b, "\"ble\":{\"linked\":%s},", ba_ble_linked() ? "true" : "false");
    put(&b, "\"wifi\":{\"mode\":\"%s\",\"configured\":%s,\"connected\":%s,\"ssid\":", w.mode,
        w.sta_configured ? "true" : "false", w.sta_connected ? "true" : "false");
    put_str(&b, w.sta_ssid);
    put(&b, ",\"ip\":\"%s\",\"rssi\":%d,\"ap_ssid\":", w.ip, w.rssi);
    put_str(&b, w.ap_ssid);
    put(&b, ",\"ap_ip\":\"%s\",\"host\":\"%s\"},", w.ap_ip, w.host);
    put(&b, "\"bus\":{\"protocol\":\"%s\",\"backend\":\"%s\",\"bitrate\":%" PRIu32 ",\"listen_only\":%s,\"frames_total\":%" PRIu32
            ",\"frames_per_s\":%" PRIu32 ",\"rec\":%u,\"running\":%s,\"message_errors\":%" PRIu32
            ",\"rx_overflows\":%" PRIu32 "},",
        bus_protocol_name(bus_protocol()), "twai", bus_protocol_bitrate(),
        st.listen_only ? "true" : "false",
        st.frames_total, st.frames_per_s, st.rec,
        st.running ? "true" : "false", st.message_errors, st.rx_overflows);
    put(&b, "\"vehicle\":{");
    put_num(&b, "engine_rpm", v.has_engine_rpm, v.engine_rpm);
    put_num(&b, "speed_kmh", v.has_speed_kmh, v.speed_kmh);
    put_num(&b, "coolant_c", v.has_coolant_c, v.coolant_c);
    put_num(&b, "fuel_rate_lph", v.has_fuel_rate_lph, v.fuel_rate_lph);
    put_num(&b, "engine_hours", v.has_engine_hours, v.engine_hours);
    put_num(&b, "fuel_used_l", v.has_fuel_used_l, v.fuel_used_l);
    put_num(&b, "odometer_km", v.has_odometer_km, v.odometer_km);
    put_num(&b, "fuel_level_pct", v.has_fuel_level_pct, v.fuel_level_pct);
    put(&b, "\"vin\":");
    put_str(&b, st.vin);
    put(&b, ",\"dm1_lamps\":%u,\"dtcs\":[", (unsigned)v.dm1_lamps);
    ba_dtc_t dtc[BA_DTC_KEPT];
    int nd = v.active_dtcs ? status_dtcs(dtc, BA_DTC_KEPT) : 0;
    for (int i = 0; i < nd; i++)
        put(&b, "%s{\"spn\":%" PRIu32 ",\"fmi\":%u,\"oc\":%u}", i ? "," : "", dtc[i].spn, dtc[i].fmi, dtc[i].oc);
    put(&b, "]},\"requests\":[");
    int64_t now = status_now_ms();
    for (int i = 0; i < BA_REQ_KEPT; i++) {
        const ba_req_rec_t *r = &st.requests[i];
        put(&b, "%s{\"pgn\":%" PRIu32 ",\"result\":", i ? "," : "", r->pgn);
        put_str(&b, r->result ? r->result : "");
        put(&b, ",\"ago_ms\":%" PRId64 ",\"text\":", r->result ? now - r->at_ms : -1);
        put_str(&b, r->text);
        put(&b, "}");
    }
    put(&b, "]}");
    esp_err_t err = send_json(req, &b);
    free(b.p);
    return err;
}

static esp_err_t api_frames(httpd_req_t *req) {
    enum { CAP = 4096 };  // the frame log
    buf_t b = {.p = malloc(CAP), .cap = CAP};
    ba_status_t *st = malloc(sizeof *st);
    if (b.p == NULL || st == NULL) {
        free(b.p);
        free(st);
        return httpd_resp_send_500(req);
    }
    status_copy(st);
    int64_t now = status_now_ms();
    put(&b, "[");
    for (int i = 0; i < st->frames_n; i++) {
        const ba_frame_t *f = &st->frames[i].f;
        put(&b, "%s{\"ago_ms\":%" PRId64 ",\"id\":\"%0*" PRIX32 "\",\"ext\":%s,", i ? "," : "",
            now - st->frames[i].at_ms, f->extended ? 8 : 3, f->id, f->extended ? "true" : "false");
        if (f->extended) put(&b, "\"pgn\":%" PRIu32 ",\"sa\":%" PRIu32 ",", ba_j1939_pgn(f->id), f->id & 0xFF);
        put(&b, "\"data\":\"");
        for (int k = 0; k < f->dlc; k++) put(&b, "%s%02X", k ? " " : "", f->data[k]);
        put(&b, "\"}");
    }
    put(&b, "]");
    esp_err_t err = send_json(req, &b);
    free(b.p);
    free(st);
    return err;
}

// application/x-www-form-urlencoded value, decoded in place.
static void url_decode(char *s) {
    char *o = s;
    for (; *s; s++, o++) {
        if (*s == '+') {
            *o = ' ';
        } else if (*s == '%' && s[1] && s[2]) {
            char hex[3] = {s[1], s[2], 0};
            *o = (char)strtol(hex, NULL, 16);
            s += 2;
        } else {
            *o = *s;
        }
    }
    *o = 0;
}

static esp_err_t api_wifi(httpd_req_t *req) {
    char body[256] = {0};
    if (req->content_len >= sizeof body) return httpd_resp_send_err(req, HTTPD_400_BAD_REQUEST, "too long");
    int got = 0;
    while (got < (int)req->content_len) {
        int n = httpd_req_recv(req, body + got, req->content_len - got);
        if (n <= 0) return httpd_resp_send_err(req, HTTPD_400_BAD_REQUEST, "body");
        got += n;
    }
    char ssid[100] = {0}, pass[140] = {0};
    if (httpd_query_key_value(body, "ssid", ssid, sizeof ssid) != ESP_OK)
        return httpd_resp_send_err(req, HTTPD_400_BAD_REQUEST, "ssid missing");
    httpd_query_key_value(body, "password", pass, sizeof pass);
    url_decode(ssid);
    url_decode(pass);
    // Answer first: switching the radio may drop this client's access point link.
    httpd_resp_sendstr(req, "{\"ok\":true}");
    esp_err_t err = ba_wifi_set_network(ssid, pass);
    if (err != ESP_OK) ESP_LOGW(TAG, "set network: %s", esp_err_to_name(err));
    return ESP_OK;
}

static esp_err_t api_bus(httpd_req_t *req) {
    char body[64] = {0};
    if (req->content_len >= sizeof body) return httpd_resp_send_err(req, HTTPD_400_BAD_REQUEST, "too long");
    if (httpd_req_recv(req, body, req->content_len) <= 0) return httpd_resp_send_err(req, HTTPD_400_BAD_REQUEST, "body");
    char proto[16] = {0};
    if (httpd_query_key_value(body, "protocol", proto, sizeof proto) != ESP_OK)
        return httpd_resp_send_err(req, HTTPD_400_BAD_REQUEST, "protocol missing");
    fleetpulse_v1_VehicleBus bus = strcmp(proto, "j1939") == 0  ? fleetpulse_v1_VehicleBus_J1939
                                   : strcmp(proto, "obd2") == 0 ? fleetpulse_v1_VehicleBus_OBD2
                                                                : fleetpulse_v1_VehicleBus_VEHICLE_BUS_UNSPECIFIED;
    if (bus == fleetpulse_v1_VehicleBus_VEHICLE_BUS_UNSPECIFIED)
        return httpd_resp_send_err(req, HTTPD_400_BAD_REQUEST, "protocol: obd2 | j1939");
    httpd_resp_sendstr(req, "{\"ok\":true}");  // the adapter restarts right after
    bus_protocol_set(bus);
    return ESP_OK;
}

static esp_err_t api_wifi_forget(httpd_req_t *req) {
    httpd_resp_sendstr(req, "{\"ok\":true}");
    ba_wifi_forget();
    return ESP_OK;
}

esp_err_t ba_web_start(void) {
    httpd_config_t cfg = HTTPD_DEFAULT_CONFIG();
    cfg.server_port = BA_CFG_BUS_ADAPTER_WIFI_HTTP_PORT;
    httpd_handle_t h;
    ESP_RETURN_ON_ERROR(httpd_start(&h, &cfg), TAG, "start");
    const httpd_uri_t uris[] = {
        {.uri = "/", .method = HTTP_GET, .handler = page},
        {.uri = "/api/status", .method = HTTP_GET, .handler = api_status},
        {.uri = "/api/frames", .method = HTTP_GET, .handler = api_frames},
        {.uri = "/api/wifi", .method = HTTP_POST, .handler = api_wifi},
        {.uri = "/api/wifi/forget", .method = HTTP_POST, .handler = api_wifi_forget},
        {.uri = "/api/bus", .method = HTTP_POST, .handler = api_bus},
    };
    for (size_t i = 0; i < sizeof uris / sizeof uris[0]; i++) {
        ESP_RETURN_ON_ERROR(httpd_register_uri_handler(h, &uris[i]), TAG, "%s", uris[i].uri);
    }
    return ESP_OK;
}
