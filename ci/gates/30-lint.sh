#!/usr/bin/env bash
# Go static analysis (.golangci.yml) and a tidy module.
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

in_container go go mod tidy -diff
in_container golangci golangci-lint run ./...
