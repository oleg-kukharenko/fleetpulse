#!/usr/bin/env bash
# ci/run.sh — the local CI: runs every gate of ci/gates/ in the order of their
# names and prints one verdict. Settings: ci/ci.yaml.
#
#   ci/run.sh [--no-board] [GATE...]
#     --no-board  skip the gates marked `# needs: board` (the module is not
#                 connected). The verdict then says INCOMPLETE: such a run
#                 does not close a task.
#     GATE        run only the gates whose file name contains one of the words.
#
# A gate that uses the results of another one names it in a line
# `# after: NAME`; when that gate has failed in this run, the dependent gate
# is not run (BLOCKED, counted as failed).
#
# Output of every gate goes to BUILD_DIR/NAME.log, the summary to
# BUILD_DIR/report.txt. Exit code: 0 all gates passed, 1 a gate failed,
# 3 passed but incomplete (a selection was run).
# shellcheck source=ci/lib.sh
source "$(dirname "$0")/lib.sh"

selection=()
no_board=""
for arg in "$@"; do
    case "$arg" in
        --no-board) no_board=1 ;;
        -*) echo "usage: $0 [--no-board] [GATE...]" >&2; exit 2 ;;
        *) selection+=("$arg") ;;
    esac
done

log_dir="$BUILD_DIR"
mkdir -p "$log_dir"
report="$log_dir/report.txt"
: >"$report"

selected() {
    [ "${#selection[@]}" -eq 0 ] && return 0
    local word
    for word in "${selection[@]}"; do
        case "$1" in *"$word"*) return 0 ;; esac
    done
    return 1
}

failed=0
skipped=0
failed_gates=" "
started="$(date +%s)"
for gate in ci/gates/*.sh; do
    name="$(basename "$gate" .sh)"
    if ! selected "$name"; then
        skipped=$((skipped + 1))
        continue
    fi
    if [ -n "$no_board" ] && grep -qx '# needs: board' "$gate"; then
        printf '%-16s SKIPPED (--no-board)\n' "$name" | tee -a "$report"
        skipped=$((skipped + 1))
        continue
    fi
    blocker=""
    while read -r dependency; do
        case "$failed_gates" in *" $dependency "*) blocker="$dependency" ;; esac
    done < <(sed -n 's/^# after: //p' "$gate")
    if [ -n "$blocker" ]; then
        printf '%-16s BLOCKED by %s\n' "$name" "$blocker" | tee -a "$report"
        failed=$((failed + 1))
        failed_gates="$failed_gates$name "
        continue
    fi
    t0="$(date +%s)"
    if bash "$gate" >"$log_dir/$name.log" 2>&1; then
        verdict="ok"
    else
        verdict="FAILED  -> $log_dir/$name.log"
        failed=$((failed + 1))
        failed_gates="$failed_gates$name "
    fi
    printf '%-16s %-3s %4ss\n' "$name" "$verdict" "$(($(date +%s) - t0))" | tee -a "$report"
    if [ "$verdict" != "ok" ]; then
        # Long lines (linker command lines) are cut: the log has them whole.
        tail -n 30 "$log_dir/$name.log" | cut -c1-200 | sed 's/^/    | /'
    fi
done

total="$(($(date +%s) - started))"
if [ "$failed" -ne 0 ]; then
    echo "CI: FAILED ($failed), ${total}s" | tee -a "$report"
    exit 1
fi
if [ "$skipped" -ne 0 ]; then
    echo "CI: passed, but INCOMPLETE ($skipped not run), ${total}s" | tee -a "$report"
    exit 3
fi
echo "CI: all gates passed, ${total}s" | tee -a "$report"
