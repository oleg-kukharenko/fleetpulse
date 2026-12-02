// Wi-Fi of the adapter: the home / depot network (station) when it is set and
// reachable, otherwise its own setup access point; mDNS name fp-bus-xxxx.local.
// The network name and password live in NVS only (set from the web page).
#pragma once

#include <stdbool.h>

#include "esp_err.h"

typedef struct {
    const char *mode;  // "sta", "ap", "ap+sta"
    bool sta_configured;
    bool sta_connected;
    char sta_ssid[33];
    char ip[16];      // station address, "" while not connected
    int rssi;         // station link, dBm
    char ap_ssid[33]; // "" while the access point is off
    char ap_ip[16];
    char host[40];    // mDNS name with ".local"
} ba_wifi_info_t;

esp_err_t ba_wifi_start(void);
void ba_wifi_info(ba_wifi_info_t *out);
// Stores the network and connects to it (the access point stays until connected).
esp_err_t ba_wifi_set_network(const char *ssid, const char *password);
// Forgets the network: access point only.
esp_err_t ba_wifi_forget(void);
