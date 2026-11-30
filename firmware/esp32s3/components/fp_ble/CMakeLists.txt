idf_component_register(SRCS "fp_ble.c"
                       INCLUDE_DIRS "include"
                       PRIV_REQUIRES bt esp_timer fp_config)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
