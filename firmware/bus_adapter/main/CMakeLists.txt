idf_component_register(SRCS "main.c"
                       INCLUDE_DIRS "."
                       REQUIRES ba_mcp2515 esp_driver_gpio)
