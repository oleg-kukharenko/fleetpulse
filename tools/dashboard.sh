#!/usr/bin/env bash
# tools/dashboard.sh dev|build — the owner dashboard (spec §8.8) in the pinned
# node image. dev: Vite on dashboard.dev_port with /api proxied to the local
# stack (host network, so "localhost" is this machine).
# shellcheck source=ci/lib.sh disable=SC2016  # $1.. are expanded by the container sh
source "$(dirname "$0")/../ci/lib.sh"

dir="$(cfg dashboard.dir)"
case "${1:-}" in
    dev)
        CONTAINER_ARGS=(--network host -e "FLEETPULSE_API=$(cfg dashboard.dev_api)")
        in_container node sh -c 'cd "$1" && npx vite dev --port "$2" --strictPort' _ "$dir" "$(cfg dashboard.dev_port)"
        ;;
    build)
        in_container node sh -c 'cd "$1" && npm ci --no-audit --no-fund && npm run build' _ "$dir"
        ;;
    *) echo "usage: $0 dev|build" >&2; exit 2 ;;
esac
