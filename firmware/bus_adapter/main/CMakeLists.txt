idf_component_register(SRCS "main.c" "ble.c"
                       INCLUDE_DIRS "."
                       REQUIRES ba_mcp2515 ba_vehicle fp_proto bt esp_driver_gpio esp_timer nvs_flash)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
