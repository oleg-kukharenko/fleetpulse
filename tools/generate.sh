#!/usr/bin/env bash
# tools/generate.sh — regenerate every output of config/codegen/codegen.yaml
# with the pinned Go image of ci/ci.yaml (the same toolchain as the CI).
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../ci/lib.sh"

in_container go go run ./tools/cfggen generate
