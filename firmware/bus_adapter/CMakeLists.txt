# FleetPulse bus adapter firmware (ESP32-S3 + SN65HVD230 on TWAI), spec §6.14.
# Constants come from config/bus_adapter.yaml via tools/cfggen (main/ba_config_gen.h).
cmake_minimum_required(VERSION 3.16)

set(SDKCONFIG_DEFAULTS "${CMAKE_CURRENT_LIST_DIR}/sdkconfig.defaults;${CMAKE_CURRENT_LIST_DIR}/sdkconfig.gen.defaults")
# The protocol messages (nanopb) are shared with the module firmware.
set(EXTRA_COMPONENT_DIRS "${CMAKE_CURRENT_LIST_DIR}/../esp32s3/components/fp_proto")

file(STRINGS "${CMAKE_CURRENT_LIST_DIR}/../../VERSION" FP_VERSION LIMIT_COUNT 1)
execute_process(COMMAND git describe --always --dirty --abbrev=7 --exclude=*
                WORKING_DIRECTORY ${CMAKE_CURRENT_LIST_DIR}
                OUTPUT_VARIABLE FP_GIT OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
set(PROJECT_VER "${FP_VERSION}+${FP_GIT}")

include($ENV{IDF_PATH}/tools/cmake/project.cmake)
project(fleetpulse_bus_adapter)
