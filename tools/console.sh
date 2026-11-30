#!/usr/bin/env bash
# tools/console.sh PORT SECONDS [--reset] — print the module's console for a
# while, without a terminal (pyserial of the pinned ESP-IDF image). For an
# interactive session use: tools/idf.sh -p PORT monitor
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../ci/lib.sh"

[ $# -ge 2 ] || { echo "usage: $0 PORT SECONDS [--reset]" >&2; exit 2; }
CONTAINER_ARGS=(--device "$1" --group-add "$(stat -c %g "$1")")
# The image's entrypoint prints its environment set-up first; the console
# starts after the marker line of console.py. Streamed line by line.
in_container idf python tools/console.py "$@" 2>&1 | sed -un '/^--- console /,$p' | sed -u 1d
