#!/usr/bin/env bash
# Repository hygiene: no tunable values in program sources (ci.yaml:
# hardcode) and no internal documents or secrets among tracked files.
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

paths=()
patterns=()
cfg_list paths hardcode.paths
cfg_list patterns hardcode.patterns
args=()
for p in "${patterns[@]}"; do args+=(-e "$p"); done
found="$(tracked_files "${paths[@]}" | xargs -0 --no-run-if-empty grep -nE "${args[@]}" || true)"
if [ -n "$found" ]; then
    echo "tunable values in program sources (move them to config/*.yaml):" >&2
    echo "$found" >&2
    exit 1
fi
echo "hardcode: clean (${#patterns[@]} patterns)"

forbidden=()
cfg_list forbidden repository.forbidden_tracked
for p in "${forbidden[@]}"; do
    hit="$(git ls-files | grep -E "$p" || true)"
    if [ -n "$hit" ]; then
        echo "must not be tracked ($p):" >&2
        echo "$hit" >&2
        exit 1
    fi
done
echo "tracked files: clean (${#forbidden[@]} rules)"
