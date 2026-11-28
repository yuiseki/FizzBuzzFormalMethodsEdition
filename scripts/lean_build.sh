#!/usr/bin/env bash
# Check every Lean proof (specification, examples, Aeneas refinement).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
command -v lake >/dev/null || { echo "UNSUPPORTED: lake (elan) not installed"; exit 3; }
cd "$ROOT"
out=$(lake build "$@" 2>&1); code=$?
echo "$out" | grep -v '^✔\|^⣿\|^\s*$' | tail -50
[ $code -eq 0 ] || exit 1
# Any `sorry` makes Lean print a warning instead of an error: treat it as failure.
if echo "$out" | grep -q "declaration uses 'sorry'\|declaration uses \`sorry\`"; then
  echo "FAIL: a declaration uses sorry"; exit 1
fi
