#!/usr/bin/env bash
# Hardware in the loop: the flashed module over this machine's Bluetooth
# (tools/blebench): DeviceInfo, replay order, ACK drains the outbox, nothing
# acknowledged is sent again after a reconnect.
# needs: board
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

socket="$(cfg hil.dbus_socket)"
[ -S "$socket" ] || { echo "no D-Bus socket $socket: BlueZ is not running" >&2; exit 1; }
extra=()
cfg_list extra hil.container_args
CONTAINER_ARGS=("${extra[@]}" -v "$socket:$socket" -e "DBUS_SYSTEM_BUS_ADDRESS=unix:path=$socket")
in_container go go run ./tools/blebench \
    -scan-timeout "$(cfg hil.scan_timeout)" \
    -listen "$(cfg hil.listen)" \
    -min-summaries "$(cfg hil.min_replay_summaries)" \
    -connect-attempts "$(cfg hil.connect_attempts)" \
    -connect-retry "$(cfg hil.connect_retry)"
