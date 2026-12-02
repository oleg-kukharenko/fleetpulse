idf_component_register(SRCS "fp_lte.c"
                       INCLUDE_DIRS "include"
                       PRIV_REQUIRES fp_config fp_ble fp_outbox fp_proto esp_driver_gpio esp_netif esp_event
                                     esp_http_client esp_timer mbedtls)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror)
# The ingest token of the module (deploy/.env via tools/idf.sh); a build without
# it keeps the LTE status but does not upload.
if(DEFINED ENV{FP_INGEST_TOKEN} AND NOT "$ENV{FP_INGEST_TOKEN}" STREQUAL "")
    target_compile_definitions(${COMPONENT_LIB} PRIVATE FP_INGEST_TOKEN="$ENV{FP_INGEST_TOKEN}")
endif()
