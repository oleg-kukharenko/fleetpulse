#!/usr/bin/env bash
# Database access code (backend/internal/store) matches the migrations and
# the queries: sqlc diff in the pinned sqlc image (sqlc.yaml).
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

in_container sqlc diff
echo "sqlc: generated code up to date"
