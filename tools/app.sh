#!/usr/bin/env bash
# tools/app.sh build|install|run — the driver app (ADR 0004).
#   build    release APK (signed with the shared debug key, so every build
#            installs over the previous one); API URL and ingest token baked in as defaults
#            (local stack: deploy/.env, APP_INGEST_TOKEN). For a server, set
#            APP_API_URL and APP_INGEST_TOKEN in the environment.
#   install  build + adb install -r + adb reverse for the local API
#   run      install + start the app
#   publish  build + put the APK and version.json on the local stack's API
#            (GET /api/v1/app/version): installed apps offer the update.
#            With APP_PUBLISH_SSH=<ssh host> they go to the API container of
#            the stack on that server instead (the VPS).
# The phone: the one adb sees (Wi-Fi debugging works, see Memory).
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../ci/lib.sh"

adb="$(cfg app.adb)"
adb="${adb/#\~/$HOME}"
apk="$(cfg app.apk)"
api_url="${APP_API_URL:-$(cfg app.dev_api_url)}"
port="${api_url##*:}"

token() {
    if [ -n "${APP_INGEST_TOKEN:-}" ]; then
        printf '%s\n' "$APP_INGEST_TOKEN"
        return
    fi
    local env_file
    env_file="$(cfg stack.env_file)"
    [ -f "$env_file" ] || { echo "$env_file is missing (tools/stack.sh)" >&2; return 1; }
    sed -n 's/^APP_INGEST_TOKEN=//p' "$env_file"
}

# Build number: the commit count, so every new commit is a newer build (the
# self-update compares it); version name: VERSION.
build_number() { git rev-list --count HEAD; }

build() {
    local t version
    t="$(token)"
    version="$(cat VERSION)+$(git describe --always --dirty --abbrev=7 --exclude='*')"
    # shellcheck disable=SC2016  # expanded by the container's sh
    in_container app sh -c 'cd app && flutter build apk --release --build-name="$4" --build-number="$5" \
        --dart-define=API_BASE_URL="$1" --dart-define=INGEST_TOKEN="$2" --dart-define=APP_VERSION="$3"' \
        _ "$api_url" "$t" "$version" "$(cat VERSION)" "$(build_number)"
}

publish() {
    local n file sum size notes dir
    n="$(build_number)"
    file="fleetpulse-$n.apk"
    sum="$(sha256sum "$apk" | cut -d' ' -f1)"
    size="$(stat -c %s "$apk")"
    notes="$(git log -1 --format=%s)"
    dir="$(mktemp -d)"
    cp "$apk" "$dir/$file"
    python3 - "$dir/version.json" "$(cat VERSION)" "$n" "$sum" "$size" "$notes" "$file" <<'PY'
import json, sys
out, version, build, sha, size, notes, file = sys.argv[1:]
json.dump({"version": version, "build": int(build), "sha256": sha, "size_mb": round(int(size) / 1e6, 1),
           "release_notes": notes, "apk_url": f"/api/v1/app/apk/{file}"}, open(out, "w"), indent=2)
PY
    local target
    target="$(yaml config/backend.yaml app_releases.dir)"
    if [ -n "${APP_PUBLISH_SSH:-}" ]; then
        # the API container of the compose project on that server (by its labels);
        # the APK first, version.json last: apps never see a release without its file
        # shellcheck disable=SC2029  # $file and $target expand here on purpose
        tar -C "$dir" -cf - "$file" version.json | ssh "$APP_PUBLISH_SSH" "set -e
            c=\$(docker ps -q -f label=com.docker.compose.service=api -f label=com.docker.compose.project=fleetpulse)
            t=\$(mktemp -d); tar -x -C \$t
            docker cp \$t/$file \$c:$target/$file
            docker cp \$t/version.json \$c:$target/version.json
            rm -rf \$t"
    else
        "$(dirname "$0")/stack.sh" cp "$dir/$file" "api:$target/$file"
        "$(dirname "$0")/stack.sh" cp "$dir/version.json" "api:$target/version.json"
    fi
    rm -rf "$dir"
    echo "published build $n ($file)"
}

install() {
    "$adb" install -r "$apk"
    case "$api_url" in  # the local stack is reached through adb reverse
        http://localhost:* | http://127.0.0.1:*) "$adb" reverse "tcp:$port" "tcp:$port" ;;
    esac
}

case "${1:-}" in
    build) build ;;
    install)
        build
        install
        ;;
    run)
        build
        install
        "$adb" shell monkey -p team.starflow.fleetpulse_driver -c android.intent.category.LAUNCHER 1 >/dev/null
        ;;
    publish)
        build
        publish
        ;;
    *) echo "usage: $0 build|install|run|publish" >&2; exit 2 ;;
esac
