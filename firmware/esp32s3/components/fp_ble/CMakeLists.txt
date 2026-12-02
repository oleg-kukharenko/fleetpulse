idf_component_register(SRCS "fp_ble.c" "gatt.c" "stream.c" "adapter.c"
                       INCLUDE_DIRS "include"
                       REQUIRES fp_proto
                       PRIV_REQUIRES bt esp_timer fp_config fp_outbox)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
