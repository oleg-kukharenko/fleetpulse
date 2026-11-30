#!/usr/bin/env bash
# Formatting: gofmt on Go sources, shellcheck on scripts.
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/../lib.sh"

# Repository files only: a filesystem walk would also reach caches and
# vendored copies that are not ours.
go_files=()
while IFS= read -r -d '' f; do go_files+=("$f"); done < <(tracked_files '*.go')
unformatted="$(in_container go gofmt -l "${go_files[@]}")"
if [ -n "$unformatted" ]; then
    echo "not gofmt-formatted (run gofmt -w):" >&2
    echo "$unformatted" >&2
    exit 1
fi
echo "gofmt: clean"

dirs=()
cfg_list dirs sources.shell
scripts=()
while IFS= read -r -d '' f; do
    case "$f" in
        *.sh) scripts+=("$f") ;;
        *) head -n1 "$f" | grep -q '^#!.*bash' && scripts+=("$f") ;;
    esac
done < <(tracked_files "${dirs[@]}")
in_container shellcheck shellcheck -x "${scripts[@]}"
echo "shellcheck: ${#scripts[@]} scripts clean"
