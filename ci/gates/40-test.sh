#!/usr/bin/env bash
# Go tests with the race detector.
# after: 20-config
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

in_container go go test -race -count=1 ./...
