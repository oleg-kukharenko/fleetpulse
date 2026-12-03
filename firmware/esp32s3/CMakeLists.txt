# FleetPulse on-board module firmware (ESP-IDF).
# sdkconfig.gen.defaults is generated from config/*.yaml by tools/cfggen and
# applied after the hand-written board defaults.
cmake_minimum_required(VERSION 3.16)

set(SDKCONFIG_DEFAULTS "${CMAKE_CURRENT_LIST_DIR}/sdkconfig.defaults;${CMAKE_CURRENT_LIST_DIR}/sdkconfig.gen.defaults")

# Firmware version (spec §6.13 DeviceInfo): the product version of the monorepo
# (VERSION) + the git short sha, "-dirty" for uncommitted changes.
file(STRINGS "${CMAKE_CURRENT_LIST_DIR}/../../VERSION" FP_VERSION LIMIT_COUNT 1)
execute_process(COMMAND git describe --always --dirty --abbrev=7 --exclude=*
                WORKING_DIRECTORY ${CMAKE_CURRENT_LIST_DIR}
                OUTPUT_VARIABLE FP_GIT OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
set(PROJECT_VER "${FP_VERSION}+${FP_GIT}")

include($ENV{IDF_PATH}/tools/cmake/project.cmake)
project(fleetpulse)
