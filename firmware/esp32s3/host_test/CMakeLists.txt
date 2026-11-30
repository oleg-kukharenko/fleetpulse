# Host tests of the platform-independent firmware modules (ТЗ §8.12):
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
