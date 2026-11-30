idf_component_register(SRCS "fp_gps.c" "nmea.c"
                       INCLUDE_DIRS "include"
                       PRIV_REQUIRES fp_config esp_driver_uart esp_timer)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
