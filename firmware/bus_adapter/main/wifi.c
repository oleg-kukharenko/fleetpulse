#include "wifi.h"

#include <stdio.h>
#include <string.h>

#include "ba_config_gen.h"
#include "esp_check.h"
#include "esp_event.h"
#include "esp_log.h"
#include "esp_mac.h"
#include "esp_netif.h"
#include "esp_timer.h"
#include "esp_wifi.h"
#include "mdns.h"
#include "nvs.h"

#define CFG(x) BA_CFG_BUS_ADAPTER_WIFI_##x
#define NVS_NS "ba_wifi"

static const char *TAG = "wifi";

static esp_netif_t *s_sta, *s_ap;
static esp_timer_handle_t s_fallback;  // the network did not come up in time: open the access point
static esp_timer_handle_t s_retry;     // reconnect attempt after a lost network
static char s_ssid[33], s_pass[65];
static char s_ap_ssid[33], s_host[32];
static volatile bool s_connected, s_ap_on;

static bool load(void) {
    nvs_handle_t h;
    if (nvs_open(NVS_NS, NVS_READONLY, &h) != ESP_OK) return false;
    size_t n1 = sizeof s_ssid, n2 = sizeof s_pass;
    bool ok = nvs_get_str(h, "ssid", s_ssid, &n1) == ESP_OK && nvs_get_str(h, "pass", s_pass, &n2) == ESP_OK &&
              s_ssid[0] != 0;
    nvs_close(h);
    if (!ok) s_ssid[0] = s_pass[0] = 0;
    return ok;
}

static void apply_sta(void) {
    wifi_config_t c = {0};
    strncpy((char *)c.sta.ssid, s_ssid, sizeof c.sta.ssid);
    strncpy((char *)c.sta.password, s_pass, sizeof c.sta.password);
    c.sta.threshold.authmode = s_pass[0] ? WIFI_AUTH_WPA2_PSK : WIFI_AUTH_OPEN;
    esp_wifi_set_config(WIFI_IF_STA, &c);
}

static void ap_on(void) {
    if (s_ap_on) return;
    wifi_config_t c = {0};
    strncpy((char *)c.ap.ssid, s_ap_ssid, sizeof c.ap.ssid);
    c.ap.ssid_len = (uint8_t)strlen(s_ap_ssid);
    c.ap.channel = CFG(AP_CHANNEL);
    c.ap.max_connection = CFG(AP_MAX_CLIENTS);
    c.ap.authmode = WIFI_AUTH_OPEN;  // setup only; closes as soon as the network is reached
    esp_wifi_set_mode(s_ssid[0] ? WIFI_MODE_APSTA : WIFI_MODE_AP);
    esp_wifi_set_config(WIFI_IF_AP, &c);
    s_ap_on = true;
    esp_netif_ip_info_t ip = {0};
    esp_netif_get_ip_info(s_ap, &ip);
    printf("[wifi] access point %s: http://" IPSTR " or http://%s.local\n", s_ap_ssid, IP2STR(&ip.ip), s_host);
}

static void ap_off(void) {
    if (!s_ap_on) return;
    esp_wifi_set_mode(WIFI_MODE_STA);
    s_ap_on = false;
    printf("[wifi] access point off\n");
}

static void fallback(void *arg) {
    (void)arg;
    if (!s_connected) {
        printf("[wifi] network %s not reached\n", s_ssid);
        ap_on();
    }
}

static void retry(void *arg) {
    (void)arg;
    if (!s_connected && s_ssid[0]) esp_wifi_connect();
}

static void on_event(void *arg, esp_event_base_t base, int32_t id, void *data) {
    (void)arg;
    (void)data;
    if (base == WIFI_EVENT && id == WIFI_EVENT_STA_START) {
        if (s_ssid[0]) esp_wifi_connect();
    } else if (base == WIFI_EVENT && id == WIFI_EVENT_STA_DISCONNECTED) {
        bool was = s_connected;
        s_connected = false;
        if (was) printf("[wifi] network lost\n");
        if (s_ssid[0]) {
            esp_timer_stop(s_retry);
            esp_timer_start_once(s_retry, (uint64_t)CFG(STA_RETRY_MS) * 1000);
            if (!esp_timer_is_active(s_fallback) && !s_ap_on)
                esp_timer_start_once(s_fallback, (uint64_t)CFG(STA_CONNECT_TIMEOUT_MS) * 1000);
        }
    } else if (base == IP_EVENT && id == IP_EVENT_STA_GOT_IP) {
        const ip_event_got_ip_t *e = data;
        s_connected = true;
        esp_timer_stop(s_fallback);
        esp_timer_stop(s_retry);
        printf("[wifi] connected to %s: http://" IPSTR " or http://%s.local\n", s_ssid, IP2STR(&e->ip_info.ip),
               s_host);
        ap_off();
    }
}

esp_err_t ba_wifi_start(void) {
    uint8_t mac[6];
    ESP_RETURN_ON_ERROR(esp_read_mac(mac, ESP_MAC_BT), TAG, "MAC");  // the same suffix as the BLE name
    snprintf(s_ap_ssid, sizeof s_ap_ssid, "%s%02X%02X", CFG(AP_SSID_PREFIX), mac[4], mac[5]);
    snprintf(s_host, sizeof s_host, "%s%02x%02x", CFG(HOSTNAME_PREFIX), mac[4], mac[5]);

    ESP_RETURN_ON_ERROR(esp_netif_init(), TAG, "netif");
    ESP_RETURN_ON_ERROR(esp_event_loop_create_default(), TAG, "event loop");
    s_sta = esp_netif_create_default_wifi_sta();
    s_ap = esp_netif_create_default_wifi_ap();
    esp_netif_set_hostname(s_sta, s_host);
    wifi_init_config_t init = WIFI_INIT_CONFIG_DEFAULT();
    ESP_RETURN_ON_ERROR(esp_wifi_init(&init), TAG, "init");
    ESP_RETURN_ON_ERROR(esp_wifi_set_storage(WIFI_STORAGE_RAM), TAG, "storage");  // credentials: own NVS namespace
    ESP_RETURN_ON_ERROR(esp_event_handler_register(WIFI_EVENT, ESP_EVENT_ANY_ID, on_event, NULL), TAG, "events");
    ESP_RETURN_ON_ERROR(esp_event_handler_register(IP_EVENT, IP_EVENT_STA_GOT_IP, on_event, NULL), TAG, "events");
    const esp_timer_create_args_t tf = {.callback = fallback, .name = "wifi_fallback"};
    const esp_timer_create_args_t tr = {.callback = retry, .name = "wifi_retry"};
    ESP_RETURN_ON_ERROR(esp_timer_create(&tf, &s_fallback), TAG, "timer");
    ESP_RETURN_ON_ERROR(esp_timer_create(&tr, &s_retry), TAG, "timer");

    if (load()) {
        ESP_RETURN_ON_ERROR(esp_wifi_set_mode(WIFI_MODE_STA), TAG, "mode");
        apply_sta();
        printf("[wifi] connecting to %s\n", s_ssid);
        esp_timer_start_once(s_fallback, (uint64_t)CFG(STA_CONNECT_TIMEOUT_MS) * 1000);
    } else {
        printf("[wifi] no network set\n");
        ap_on();
    }
    ESP_RETURN_ON_ERROR(esp_wifi_start(), TAG, "start");

    ESP_RETURN_ON_ERROR(mdns_init(), TAG, "mDNS");
    mdns_hostname_set(s_host);
    mdns_instance_name_set(s_ap_ssid);
    mdns_service_add(NULL, "_http", "_tcp", CFG(HTTP_PORT), NULL, 0);
    return ESP_OK;
}

void ba_wifi_info(ba_wifi_info_t *out) {
    memset(out, 0, sizeof *out);
    out->mode = s_ap_on ? (s_ssid[0] ? "ap+sta" : "ap") : "sta";
    out->sta_configured = s_ssid[0] != 0;
    out->sta_connected = s_connected;
    strncpy(out->sta_ssid, s_ssid, sizeof out->sta_ssid - 1);
    snprintf(out->host, sizeof out->host, "%s.local", s_host);
    esp_netif_ip_info_t ip;
    if (s_connected && esp_netif_get_ip_info(s_sta, &ip) == ESP_OK) {
        snprintf(out->ip, sizeof out->ip, IPSTR, IP2STR(&ip.ip));
        wifi_ap_record_t rec;
        if (esp_wifi_sta_get_ap_info(&rec) == ESP_OK) out->rssi = rec.rssi;
    }
    if (s_ap_on) {
        strncpy(out->ap_ssid, s_ap_ssid, sizeof out->ap_ssid - 1);
        if (esp_netif_get_ip_info(s_ap, &ip) == ESP_OK) snprintf(out->ap_ip, sizeof out->ap_ip, IPSTR, IP2STR(&ip.ip));
    }
}

esp_err_t ba_wifi_set_network(const char *ssid, const char *password) {
    if (ssid == NULL || ssid[0] == 0 || strlen(ssid) >= sizeof s_ssid || strlen(password) >= sizeof s_pass)
        return ESP_ERR_INVALID_ARG;
    nvs_handle_t h;
    ESP_RETURN_ON_ERROR(nvs_open(NVS_NS, NVS_READWRITE, &h), TAG, "NVS");
    esp_err_t err = nvs_set_str(h, "ssid", ssid);
    if (err == ESP_OK) err = nvs_set_str(h, "pass", password);
    if (err == ESP_OK) err = nvs_commit(h);
    nvs_close(h);
    ESP_RETURN_ON_ERROR(err, TAG, "NVS write");
    strcpy(s_ssid, ssid);
    strcpy(s_pass, password);
    s_connected = false;
    esp_wifi_disconnect();
    esp_wifi_set_mode(s_ap_on ? WIFI_MODE_APSTA : WIFI_MODE_STA);
    apply_sta();
    printf("[wifi] network set: %s, connecting\n", s_ssid);
    esp_timer_stop(s_fallback);
    if (!s_ap_on) esp_timer_start_once(s_fallback, (uint64_t)CFG(STA_CONNECT_TIMEOUT_MS) * 1000);
    return esp_wifi_connect();
}

esp_err_t ba_wifi_forget(void) {
    nvs_handle_t h;
    if (nvs_open(NVS_NS, NVS_READWRITE, &h) == ESP_OK) {
        nvs_erase_all(h);
        nvs_commit(h);
        nvs_close(h);
    }
    s_ssid[0] = s_pass[0] = 0;
    s_connected = false;
    esp_timer_stop(s_fallback);
    esp_timer_stop(s_retry);
    esp_wifi_disconnect();
    s_ap_on = false;
    ap_on();
    printf("[wifi] network forgotten\n");
    return ESP_OK;
}
