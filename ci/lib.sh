# shellcheck shell=bash
# Common part of the CI gates: sourced, never run.
# shellcheck source=tools/common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tools/common.sh"

# ci/local.env (not committed): this machine's settings, e.g. FLUTTER_SDK.
if [ -f "$(dirname "${BASH_SOURCE[0]}")/local.env" ]; then
    set -a
    # shellcheck disable=SC1091
    source "$(dirname "${BASH_SOURCE[0]}")/local.env"
    set +a
fi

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

# image_ref IMAGE_KEY — the image to run: the pinned tag, or a toolchain
# built from containers.images.KEY.build (Dockerfile + args), tagged by a
# hash of both and built only when that tag is missing.
image_ref() {
    local key="$1" dockerfile args=() tag a
    if ! dockerfile="$(cfg "containers.images.$key.build.dockerfile" 2>/dev/null)"; then
        cfg "containers.images.$key.image"
        return
    fi
    cfg_list args "containers.images.$key.build.args"
    tag="fleetpulse-ci/$key:$( { cat "$dockerfile"; printf '%s\n' "${args[@]}"; } | sha256sum | cut -c1-12)"
    if ! docker image inspect "$tag" >/dev/null 2>&1; then
        local build_args=()
        for a in "${args[@]}"; do build_args+=(--build-arg "$a"); done
        echo "building toolchain image $tag" >&2
        docker build -q -f "$dockerfile" "${build_args[@]}" -t "$tag" "$(dirname "$dockerfile")" >&2
    fi
    echo "$tag"
}

# in_container IMAGE_KEY COMMAND... — run a command in the pinned image
# containers.images.IMAGE_KEY with the repository at /src (as the current
# user, so files it writes stay ours) and the shared cache at /cache.
in_container() {
    local key="$1" image cache opts=() e m
    image="$(image_ref "$key")"
    shift
    cache="$ROOT/$(cfg containers.cache_dir)"
    mkdir -p "$cache/home"
    local list=()
    cfg_list list containers.env
    for e in "${list[@]}"; do opts+=(-e "$e"); done
    cfg_list list "containers.images.$key.cache_mounts"
    for m in "${list[@]}"; do
        [ -n "$m" ] || continue
        mkdir -p "$cache/${m%%:*}"
        opts+=(-v "$cache/${m%%:*}:${m#*:}")
    done
    # host_mounts: "<host path>:<container path>" — toolchains kept on the
    # host because of their size (ADR 0002); "~" is the user's home and
    # "${VAR:-default}" takes the host path from the environment.
    cfg_list list "containers.images.$key.host_mounts" 2>/dev/null || list=()
    for m in "${list[@]}"; do
        [ -n "$m" ] || continue
        local host="${m%%:/*}"
        local target="${m#"$host":}"
        if [[ $host =~ ^\$\{([A-Za-z_][A-Za-z0-9_]*):-(.*)\}$ ]]; then
            local var="${BASH_REMATCH[1]}"
            host="${!var:-${BASH_REMATCH[2]}}"
        fi
        host="${host/#\~/$HOME}"
        [ -e "$host" ] || { echo "host mount $host is missing (containers.images.$key.host_mounts)" >&2; return 1; }
        # a target inside the cache: create its parent as us, not as root
        [[ $target == /cache/* ]] && mkdir -p "$cache/$(dirname "${target#/cache/}")"
        opts+=(-v "$host:$target")
    done
    # run_args: docker run options of the image (ci.yaml).
    cfg_list list "containers.images.$key.run_args" 2>/dev/null || list=()
    for m in "${list[@]}"; do
        [ -n "$m" ] && opts+=("$m")
    done
    # CONTAINER_ARGS (array, optional): extra docker run options, e.g. a device.
    docker run --rm --init \
        ${CONTAINER_ARGS[@]+"${CONTAINER_ARGS[@]}"} \
        -u "$(id -u):$(id -g)" \
        -v "$ROOT:/src" -w /src \
        -v "$cache:/cache" \
        "${opts[@]}" \
        "$image" "$@"
}
