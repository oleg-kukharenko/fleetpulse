#!/usr/bin/env bash
# Firmware: idf.py build of the module (esp32s3) and the bus adapter (esp32s3)
# in the pinned ESP-IDF image, with the generated configuration.
# after: 20-config
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

build_one() {
    local project="$1" build="$2"
    mkdir -p "$build"
    # sdkconfig is derived from the defaults files; ESP-IDF applies defaults
    # only to options missing from an existing file, so the CI always derives
    # it afresh.
    rm -f "$build/sdkconfig"
    in_container idf idf.py -C "$project" -B "$build" -D SDKCONFIG="/src/$build/sdkconfig" build
    ls -l "$build"/*.bin
}

build_one "$(cfg firmware.project)" "$(cfg firmware.ci_build_dir)"
build_one "$(cfg firmware.adapter_project)" "$(cfg firmware.adapter_ci_build_dir)"
