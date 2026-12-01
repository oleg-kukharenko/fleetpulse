#!/usr/bin/env bash
# Protocol: buf lint, generated Go / TS / nanopb code up to date, and the Go
# runtime version equal to the generator version (ci.yaml proto image args).
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

tools/proto.sh lint
echo "buf lint: clean"
tools/proto.sh check

want="$(cfg containers.images.proto.build.args | sed -n 's/^PROTOC_GEN_GO_VERSION=//p')"
have="$(awk '$1 == "google.golang.org/protobuf" {print $2}' go.mod)"
if [ "$want" != "$have" ]; then
    echo "go.mod has google.golang.org/protobuf $have, the generator is $want: align them" >&2
    exit 1
fi
echo "protobuf-go runtime $have = generator $want"
