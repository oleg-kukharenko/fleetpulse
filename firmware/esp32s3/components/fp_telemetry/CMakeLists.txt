idf_component_register(SRCS "fp_telemetry.c"
                       INCLUDE_DIRS "include"
                       REQUIRES fp_motion fp_proto
                       PRIV_REQUIRES fp_ble fp_config fp_outbox fp_io fp_gps nvs_flash esp_timer)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
