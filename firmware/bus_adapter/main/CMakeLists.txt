idf_component_register(SRCS "main.c" "ble.c" "status.c" "wifi.c" "web.c" "twai_bus.c" "requests.c" "bus_protocol.c"
                       INCLUDE_DIRS "."
                       EMBED_TXTFILES "web/gen/index.html"
                       REQUIRES ba_vehicle ba_j1939req ba_obd2 fp_proto bt esp_driver_gpio esp_timer nvs_flash
                                esp_wifi esp_netif esp_event esp_http_server esp_app_format driver)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
