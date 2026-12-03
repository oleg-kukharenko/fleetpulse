#!/usr/bin/env bash
# Owner dashboard (spec §8.8): locked dependencies, type check (svelte-check,
# warnings fail), unit tests (vitest), production build.
# shellcheck source=ci/lib.sh disable=SC2016  # $1 is expanded by the container sh
source "$(dirname "$0")/../lib.sh"

in_container node sh -c '
    set -e
    cd "$1"
    npm ci --no-audit --no-fund
    npm run check
    npx vitest run
    npm run build
' _ "$(cfg dashboard.dir)"
