#!/usr/bin/env bash
# The checks CI runs, for running by hand before a commit. Imports first (twice,
# since a fresh clone's first import is the one that writes the class cache) and
# prints only what went wrong.
#
#   ./run_checks.sh                     # with `godot` on the PATH
#   GODOT=/path/to/Godot ./run_checks.sh
set -uo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
GODOT="${GODOT:-godot}"
if ! command -v "$GODOT" >/dev/null 2>&1; then
  mac=/Applications/Godot.app/Contents/MacOS/Godot
  if [ -x "$mac" ]; then
    GODOT="$mac"
  else
    echo "no Godot found: put it on the PATH or set GODOT=" >&2
    exit 2
  fi
fi

log="$(mktemp)"
trap 'rm -f "$log"' EXIT

"$GODOT" --headless --path . --import >/dev/null 2>&1
"$GODOT" --headless --path . --import >"$log" 2>&1
if grep -E "SCRIPT ERROR|Parse Error|Failed to load script" "$log"; then
  echo "the import failed" >&2
  exit 1
fi

if grep -rnE "^[[:space:]]*for [A-Za-z_]+ in \\[" --include="*.gd" src; then
  echo "iterate a typed array, not a bare literal (see docs/ARCHITECTURE.md)" >&2
  exit 1
fi

"$GODOT" --headless --fixed-fps 60 --path . --script src/dev/ci_check.gd >"$log" 2>&1
status=$?
grep -E "FAIL|SCRIPT ERROR|check\(s\) failed" "$log"
if [ "$status" -ne 0 ]; then
  echo "checks failed (exit $status)" >&2
else
  echo "all checks passed"
fi
exit "$status"
