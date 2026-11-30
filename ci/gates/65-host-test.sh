#!/usr/bin/env bash
# Host tests of the platform-independent firmware modules (NMEA parser, next:
# detector): host compiler with ASan + UBSan, Unity from ESP-IDF, ctest.
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

src="$(cfg firmware.host_test)"
build="$(cfg firmware.host_test_build_dir)"
envs=()
cfg_list envs firmware.host_test_env

in_container idf cmake -S "$src" -B "$build" -G Ninja
in_container idf cmake --build "$build"
in_container idf env "${envs[@]}" ctest --test-dir "$build" --output-on-failure
