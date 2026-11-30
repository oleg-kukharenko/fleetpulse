idf_component_register(SRCS "fp_imu.c" "icm20948.c"
                       INCLUDE_DIRS "include"
                       PRIV_REQUIRES fp_config esp_driver_i2c esp_timer)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
