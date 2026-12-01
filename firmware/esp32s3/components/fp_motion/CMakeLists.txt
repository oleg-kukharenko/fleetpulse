# calib.c and detector.c are platform-independent (host_test/); fp_motion.c
# is the ESP-IDF glue: motion_task, NVS, window statistics.
idf_component_register(SRCS "fp_motion.c" "calib.c" "detector.c" "trip_fsm.c"
                       INCLUDE_DIRS "include"
                       REQUIRES fp_imu
                       PRIV_REQUIRES fp_config nvs_flash)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
