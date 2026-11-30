# shellcheck shell=bash
# Common part of the CI gates: sourced, never run.
# shellcheck source=tools/common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tools/common.sh"

# cfg KEY.PATH — a value of ci/ci.yaml (a list: one item per line).
cfg() {
    yaml ci/ci.yaml "$1"
}

# cfg_list VAR KEY.PATH — a list of ci/ci.yaml into the array VAR.
cfg_list() {
    local out
    out="$(cfg "$2")"
    mapfile -t "$1" <<<"$out"
}

BUILD_DIR="$(cfg build_dir)"
export BUILD_DIR

# in_container IMAGE_KEY COMMAND... — run a command in the pinned image
# containers.images.IMAGE_KEY with the repository at /src (as the current
# user, so files it writes stay ours) and the shared cache at /cache.
in_container() {
    local image cache envs=() e
    image="$(cfg "containers.images.$1")"
    shift
    cache="$ROOT/$(cfg containers.cache_dir)"
    mkdir -p "$cache/home"
    local list=()
    cfg_list list containers.env
    for e in "${list[@]}"; do envs+=(-e "$e"); done
    docker run --rm --init \
        -u "$(id -u):$(id -g)" \
        -v "$ROOT:/src" -w /src \
        -v "$cache:/cache" \
        "${envs[@]}" \
        "$image" "$@"
}
