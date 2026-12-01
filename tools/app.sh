#!/usr/bin/env bash
# tools/app.sh build|install|run — the driver app (ADR 0004).
#   build    debug APK; API URL and ingest token baked in as defaults
#            (local stack: deploy/.env, APP_INGEST_TOKEN)
#   install  adb install -r + adb reverse for the local API
#   run      build + install + start the app
# The phone: the one adb sees (Wi-Fi debugging works, see Memory).
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../ci/lib.sh"

adb="$(cfg app.adb)"
adb="${adb/#\~/$HOME}"
apk="$(cfg app.apk)"
api_url="$(cfg app.dev_api_url)"
port="${api_url##*:}"

token() {
    local env_file
    env_file="$(cfg stack.env_file)"
    [ -f "$env_file" ] || { echo "$env_file is missing (tools/stack.sh)" >&2; return 1; }
    sed -n 's/^APP_INGEST_TOKEN=//p' "$env_file"
}

build() {
    local t version
    t="$(token)"
    version="$(cat VERSION)+$(git describe --always --dirty --abbrev=7 --exclude='*')"
    # shellcheck disable=SC2016  # expanded by the container's sh
    in_container app sh -c 'cd app && flutter build apk --debug \
        --dart-define=API_BASE_URL="$1" --dart-define=INGEST_TOKEN="$2" --dart-define=APP_VERSION="$3"' \
        _ "$api_url" "$t" "$version"
}

install() {
    "$adb" install -r "$apk"
    "$adb" reverse "tcp:$port" "tcp:$port"
}

case "${1:-}" in
    build) build ;;
    install) install ;;
    run)
        build
        install
        "$adb" shell monkey -p team.starflow.fleetpulse_driver -c android.intent.category.LAUNCHER 1 >/dev/null
        ;;
    *) echo "usage: $0 build|install|run" >&2; exit 2 ;;
esac
