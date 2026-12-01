#!/usr/bin/env bash
# Integration tests (go test -tags integration) against a throwaway
# TimescaleDB on a private docker network; both are removed afterwards.
# after: 40-test
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

run_id="fpci-$$"
net="$run_id-net"
db="$run_id-db"
password="$(cfg integration.db_password)"
name="$(cfg integration.db_name)"
cleanup() {
    docker rm -f "$db" >/dev/null 2>&1 || true
    docker network rm "$net" >/dev/null 2>&1 || true
}
trap cleanup EXIT

docker network create "$net" >/dev/null
docker run -d --rm --name "$db" --network "$net" \
    -e POSTGRES_PASSWORD="$password" -e POSTGRES_DB="$name" \
    "$(image_ref timescaledb)" >/dev/null

deadline=$(( $(date +%s) + $(cfg integration.ready_timeout_s) ))
# Over TCP: during initialisation the image runs a temporary server on the
# unix socket only, which would answer a socket check too early.
until docker exec "$db" pg_isready -h 127.0.0.1 -U postgres -d "$name" >/dev/null 2>&1; do
    [ "$(date +%s)" -lt "$deadline" ] || { echo "database not ready" >&2; docker logs "$db" >&2; exit 1; }
    sleep 1
done

CONTAINER_ARGS=(--network "$net" -e "DATABASE_URL=postgres://postgres:$password@$db:5432/$name?sslmode=disable")
# -p 1: the packages share one database and truncate it
in_container go go test -race -count=1 -p 1 -tags "$(cfg integration.go_test_tags)" ./backend/...
