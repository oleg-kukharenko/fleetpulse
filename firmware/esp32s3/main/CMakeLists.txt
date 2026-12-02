idf_component_register(SRCS "main.c"
                       PRIV_REQUIRES nvs_flash fp_config fp_io fp_ble fp_imu fp_gps fp_motion fp_outbox fp_telemetry fp_control fp_lte)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
