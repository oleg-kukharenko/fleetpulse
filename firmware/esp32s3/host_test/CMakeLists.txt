# Host tests of the platform-independent firmware modules (spec §8.12):
# built with the host compiler, ASan + UBSan, Unity from the ESP-IDF tree.
# Run by CI gate 65-host-test.
cmake_minimum_required(VERSION 3.16)
project(fleetpulse_host_tests C)
enable_testing()

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(SANITIZERS -fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer)

set(COMPONENTS ${CMAKE_CURRENT_LIST_DIR}/../components)
set(FIXTURES ${CMAKE_CURRENT_LIST_DIR}/fixtures)
set(UNITY_DIR $ENV{IDF_PATH}/components/unity/unity/src)

add_library(unity STATIC ${UNITY_DIR}/unity.c)
target_include_directories(unity PUBLIC ${UNITY_DIR})
target_compile_definitions(unity PUBLIC UNITY_INCLUDE_DOUBLE)
target_compile_options(unity PRIVATE ${SANITIZERS})

# fp_host_test(NAME SOURCES... INCLUDES dir...)
function(fp_host_test name)
    cmake_parse_arguments(T "" "" "SOURCES;INCLUDES" ${ARGN})
    add_executable(${name} ${T_SOURCES})
    target_include_directories(${name} PRIVATE ${T_INCLUDES})
    target_compile_options(${name} PRIVATE -Wall -Wextra -Werror ${SANITIZERS})
    target_link_options(${name} PRIVATE ${SANITIZERS})
    target_compile_definitions(${name} PRIVATE FIXTURES="${FIXTURES}")
    target_link_libraries(${name} PRIVATE unity m)
    add_test(NAME ${name} COMMAND ${name})
endfunction()

fp_host_test(test_nmea
    SOURCES test_nmea.c ${COMPONENTS}/fp_gps/nmea.c
    INCLUDES ${COMPONENTS}/fp_gps/include)

fp_host_test(test_detector
    SOURCES test_detector.c ${COMPONENTS}/fp_motion/calib.c ${COMPONENTS}/fp_motion/detector.c
    INCLUDES ${COMPONENTS}/fp_motion/include ${COMPONENTS}/fp_config/include)

set(PROTO ${COMPONENTS}/fp_proto)
fp_host_test(test_proto
    SOURCES test_proto.c ${PROTO}/gen/fleetpulse/v1/fleetpulse.pb.c
            ${PROTO}/nanopb/pb_common.c ${PROTO}/nanopb/pb_encode.c ${PROTO}/nanopb/pb_decode.c
    INCLUDES ${PROTO}/gen ${PROTO}/nanopb)
target_compile_definitions(test_proto PRIVATE GOLDEN="${CMAKE_CURRENT_LIST_DIR}/../../../proto/testdata/golden")

fp_host_test(test_trip
    SOURCES test_trip.c ${COMPONENTS}/fp_motion/trip_fsm.c
    INCLUDES ${COMPONENTS}/fp_motion/include ${COMPONENTS}/fp_config/include)

fp_host_test(test_ring
    SOURCES test_ring.c ${COMPONENTS}/fp_outbox/ring.c
    INCLUDES ${COMPONENTS}/fp_outbox/include)

# Bus adapter (firmware/bus_adapter): J1939 request library, copied with its
# tests from the owner's BLE project (components/ba_j1939req/README.md).
set(ADAPTER_COMPONENTS ${CMAKE_CURRENT_LIST_DIR}/../../bus_adapter/components)
fp_host_test(test_j1939req
    SOURCES test_j1939req.c ${ADAPTER_COMPONENTS}/ba_j1939req/j1939req.c
    INCLUDES ${ADAPTER_COMPONENTS}/ba_j1939req/include)

fp_host_test(test_ba_vehicle
    SOURCES test_ba_vehicle.c ${ADAPTER_COMPONENTS}/ba_vehicle/ba_vehicle.c
    INCLUDES ${ADAPTER_COMPONENTS}/ba_vehicle/include ${PROTO}/gen ${PROTO}/nanopb)

fp_host_test(test_ba_obd2
    SOURCES test_ba_obd2.c ${ADAPTER_COMPONENTS}/ba_obd2/ba_obd2.c ${ADAPTER_COMPONENTS}/ba_vehicle/ba_vehicle.c
    INCLUDES ${ADAPTER_COMPONENTS}/ba_obd2/include ${ADAPTER_COMPONENTS}/ba_vehicle/include ${PROTO}/gen ${PROTO}/nanopb)
