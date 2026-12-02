// The adapter's web page and JSON API over Wi-Fi: GET / (page),
// GET /api/status, GET /api/frames, POST /api/wifi (ssid, password),
// POST /api/wifi/forget.
#pragma once

#include "esp_err.h"

esp_err_t ba_web_start(void);
