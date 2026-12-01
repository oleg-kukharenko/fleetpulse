idf_component_register(SRCS "fp_control.c"
                       INCLUDE_DIRS "include"
                       REQUIRES fp_proto
                       PRIV_REQUIRES fp_config fp_ble fp_outbox fp_motion fp_telemetry fp_io fp_gps esp_app_format esp_timer
                                     esp_hw_support)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
