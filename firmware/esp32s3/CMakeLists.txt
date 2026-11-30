# FleetPulse on-board module firmware (ESP-IDF).
# sdkconfig.gen.defaults is generated from config/*.yaml by tools/cfggen and
# applied after the hand-written board defaults.
cmake_minimum_required(VERSION 3.16)

set(SDKCONFIG_DEFAULTS "${CMAKE_CURRENT_LIST_DIR}/sdkconfig.defaults;${CMAKE_CURRENT_LIST_DIR}/sdkconfig.gen.defaults")

include($ENV{IDF_PATH}/tools/cmake/project.cmake)
project(fleetpulse)
