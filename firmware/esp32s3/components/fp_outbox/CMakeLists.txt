# ring.c is platform-independent (host_test/); fp_outbox.c is the ESP-IDF
# glue: PSRAM rings, device identity in NVS, nanopb encoding.
idf_component_register(SRCS "fp_outbox.c" "ring.c"
                       INCLUDE_DIRS "include"
                       REQUIRES fp_proto
                       PRIV_REQUIRES fp_config nvs_flash esp_hw_support esp_timer)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
