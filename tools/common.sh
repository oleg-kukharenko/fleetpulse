# shellcheck shell=bash
# Common part of the project scripts: sourced, never run.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# yaml FILE KEY.PATH — a value of a YAML file (a list: one item per line).
yaml() {
    python3 "$ROOT/tools/cfg.py" "$ROOT/$1" "$2"
}

# tracked_files PATHSPEC... — files of the repository (tracked or new, not
# ignored), NUL-separated.
tracked_files() {
    git ls-files -z --cached --others --exclude-standard -- "$@"
}
