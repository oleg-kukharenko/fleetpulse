#!/usr/bin/env bash
# Firmware: idf.py build for esp32s3 in the pinned ESP-IDF image, with the
# generated configuration (fp_config_gen.h, sdkconfig.gen.defaults).
# after: 20-config
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

project="$(cfg firmware.project)"
build="$(cfg firmware.ci_build_dir)"
mkdir -p "$build"
# sdkconfig is derived from sdkconfig.defaults + sdkconfig.gen.defaults;
# ESP-IDF applies defaults only to options missing from an existing file, so
# the CI always derives it afresh.
rm -f "$build/sdkconfig"
in_container idf idf.py -C "$project" -B "$build" -D SDKCONFIG="/src/$build/sdkconfig" build
ls -l "$build"/*.bin
