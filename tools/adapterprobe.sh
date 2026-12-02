#!/usr/bin/env bash
# tools/adapterprobe.sh [FLAGS] — the bus adapter over this machine's
# Bluetooth (tools/adapterprobe): find, read VehicleData, print notifications.
# Runs in the pinned Go image with BlueZ's D-Bus socket, as gate 80-hil.
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../ci/lib.sh"

socket="$(cfg hil.dbus_socket)"
[ -S "$socket" ] || { echo "no D-Bus socket $socket: BlueZ is not running" >&2; exit 1; }
extra=()
cfg_list extra hil.container_args
CONTAINER_ARGS=("${extra[@]}" -v "$socket:$socket" -e "DBUS_SYSTEM_BUS_ADDRESS=unix:path=$socket")
in_container go go run ./tools/adapterprobe "$@"
