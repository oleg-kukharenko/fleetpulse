#!/usr/bin/env bash
# tools/idf.sh [-p PORT] ARGS... — idf.py for the firmware project in the
# pinned ESP-IDF image of ci/ci.yaml; nothing is installed on the host.
#
#   tools/idf.sh build
#   tools/idf.sh -p /dev/ttyACM0 flash monitor
#
# With -p the serial port is passed into the container. Builds go to the
# project's own build/ directory (the CI uses a separate one).
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../ci/lib.sh"

CONTAINER_ARGS=()
args=()
while [ $# -gt 0 ]; do
    case "$1" in
        -p)
            [ $# -ge 2 ] || { echo "usage: $0 [-p PORT] ARGS..." >&2; exit 2; }
            CONTAINER_ARGS+=(--device "$2" --group-add "$(stat -c %g "$2")")
            args+=(-p "$2")
            shift 2
            ;;
        *) args+=("$1"); shift ;;
    esac
done
if [ -t 0 ] && [ -t 1 ]; then CONTAINER_ARGS+=(-it); fi

project="$(cfg firmware.project)"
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
