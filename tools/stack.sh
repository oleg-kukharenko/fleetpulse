#!/usr/bin/env bash
# tools/stack.sh ARGS... — docker compose for the backend stack, with the
# image pins of ci/ci.yaml (one source of versions for CI and the stack).
#   tools/stack.sh up -d --build
#   tools/stack.sh --profile demo up -d
#   tools/stack.sh logs -f api
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../ci/lib.sh"

env_file="$(cfg stack.env_file)"
[ -f "$env_file" ] || { echo "$env_file is missing: copy deploy/.env.example and set the secrets" >&2; exit 1; }
GO_IMAGE="$(cfg containers.images.go.image)" \
TIMESCALEDB_IMAGE="$(cfg containers.images.timescaledb.image)" \
RUNTIME_IMAGE="$(cfg stack.runtime_image)" \
GUARD_IMAGE="$(cfg stack.guard_image)" \
NODE_IMAGE="$(cfg containers.images.node.image)" \
WEB_IMAGE="$(cfg stack.web_image)" \
    docker compose -f "$(cfg stack.compose_file)" --env-file "$env_file" "$@"
