idf_component_register(SRCS "fp_io.c"
                       INCLUDE_DIRS "include"
                       PRIV_REQUIRES fp_config esp_timer esp_driver_gpio esp_rom led_strip)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
