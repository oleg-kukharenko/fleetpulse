#!/usr/bin/env bash
# tools/proto.sh lint|generate|check — the protocol toolchain (buf, Go, TS,
# nanopb) in the pinned proto image of ci/ci.yaml.
#   lint      buf lint
#   generate  buf generate (buf.gen.yaml) + the nanopb C runtime
#   check     generate into a scratch tree and compare with the committed
#             outputs; any difference (changed, missing, extra file) fails
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../ci/lib.sh"

runtime="$(cfg proto.nanopb_runtime)"
runtime_dir="$(cfg proto.nanopb_runtime_dir)"
files=()
cfg_list files proto.nanopb_runtime_files
dart_template="$(cfg proto.dart_template)"
dart_plugin="$(cfg proto.dart_plugin_version)"

# generate_into ROOT — all generated outputs under ROOT ("." = the repository)
generate_into() {
    local root="$1" f
    if [ "$root" = "." ]; then
        in_container proto buf generate
    else
        in_container proto buf generate -o "$root"
    fi
    # Dart (driver app): protoc-gen-dart from the pub cache, in the app image
    local out=()
    [ "$root" = "." ] || out=(-o "$root")
    # shellcheck disable=SC2016  # expanded by the container's sh
    in_container app sh -c 'dart pub global activate protoc_plugin "$1" >/dev/null && shift && buf generate --template "$@"' \
        _ "$dart_plugin" "$dart_template" ${out[@]+"${out[@]}"}
    mkdir -p "$root/$runtime_dir"
    local sources=()
    for f in "${files[@]}"; do sources+=("$runtime/$f"); done
    in_container proto cp "${sources[@]}" "/src/$root/$runtime_dir/"
}

case "${1:-}" in
    lint)
        in_container proto buf lint
        ;;
    generate)
        generate_into .
        ;;
    check)
        scratch="$(cfg proto.check_dir)"
        rm -rf "$scratch"
        mkdir -p "$scratch"
        generate_into "$scratch"
        outs=()
        yaml buf.gen.yaml 'plugins.*.out' >/dev/null
        mapfile -t outs < <(yaml buf.gen.yaml 'plugins.*.out'; yaml "$dart_template" 'plugins.*.out')
        outs+=("$runtime_dir")
        stale=0
        for out in "${outs[@]}"; do
            if ! diff -r "$scratch/$out" "$out"; then
                echo "stale generated code in $out (run tools/proto.sh generate)" >&2
                stale=1
            fi
        done
        [ "$stale" -eq 0 ] && echo "generated protocol code: ${#outs[@]} trees up to date"
        exit "$stale"
        ;;
    *)
        echo "usage: $0 lint|generate|check" >&2
        exit 2
        ;;
esac
