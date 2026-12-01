#!/usr/bin/env bash
# The driver app (ADR 0004): Flutter version, locked dependencies, generated
# code up to date (cfggen / proto gates), analysis, tests, debug APK.
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

want="$(cfg app.flutter_version)"
dir="$(cfg app.dir)"
# shellcheck disable=SC2016  # expanded by the container's sh
in_container app sh -c '
    set -e
    have="$(flutter --version --machine | sed -n "s/.*\"frameworkVersion\": *\"\([^\"]*\)\".*/\1/p")"
    [ "$have" = "$1" ] || { echo "Flutter $have mounted, ci.yaml asks for $1" >&2; exit 1; }
    cd "$2"
    flutter pub get --enforce-lockfile
    flutter analyze --fatal-infos
    dart format --line-length 120 --set-exit-if-changed lib/main.dart lib/session.dart lib/ui lib/ble lib/gateway lib/update lib/fleet lib/health test
    flutter test
    flutter build apk --debug
' _ "$want" "$dir"
