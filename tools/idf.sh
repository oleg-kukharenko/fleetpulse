#!/usr/bin/env bash
# tools/idf.sh [-p PORT] [--adapter] ARGS... — idf.py for the firmware project in the
# pinned ESP-IDF image of ci/ci.yaml; nothing is installed on the host.
#
#   tools/idf.sh build
#   tools/idf.sh -p /dev/ttyACM0 flash monitor
#   tools/idf.sh --adapter -p /dev/ttyACM0 flash   # bus adapter (ESP32-S3)
#
# With -p the serial port is passed into the container. Builds go to the
# project's own build/ directory (the CI uses a separate one).
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../ci/lib.sh"

CONTAINER_ARGS=()
args=()
project_key=firmware.project
while [ $# -gt 0 ]; do
    case "$1" in
        -p)
            [ $# -ge 2 ] || { echo "usage: $0 [-p PORT] ARGS..." >&2; exit 2; }
            CONTAINER_ARGS+=(--device "$2" --group-add "$(stat -c %g "$2")")
            args+=(-p "$2")
            shift 2
            ;;
        --adapter) project_key=firmware.adapter_project; shift ;;
        *) args+=("$1"); shift ;;
    esac
done
if [ -t 0 ] && [ -t 1 ]; then CONTAINER_ARGS+=(-it); fi
# The module's ingest token for the LTE uplink (fp_lte): taken from the
# environment, never from the repository; without it the firmware does not upload.
if [ -n "${FP_INGEST_TOKEN:-}" ]; then CONTAINER_ARGS+=(-e FP_INGEST_TOKEN); fi

project="$(cfg "$project_key")"
# sdkconfig is derived from the defaults files; ESP-IDF applies defaults only
# to options missing from an existing sdkconfig, so it is re-derived whenever
# a defaults file is newer. Settings change in the defaults or config/*.yaml,
# never through menuconfig.
for defaults in "$project"/sdkconfig*.defaults; do
    if [ "$defaults" -nt "$project/sdkconfig" ]; then
        rm -f "$project/sdkconfig"
        break
    fi
done

in_container idf idf.py -C "$project" "${args[@]}"
