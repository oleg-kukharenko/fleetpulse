#!/usr/bin/env bash
# Configuration: every document of config/ is valid in every environment
# (schema + invariants), and every generated file matches a fresh generation.
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

in_container go go run ./tools/cfggen validate
in_container go go run ./tools/cfggen check
