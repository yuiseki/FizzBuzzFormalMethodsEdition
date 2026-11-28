#!/usr/bin/env bash
# Rust -> LLBC (Charon) -> Lean (Aeneas). Writes verification/aeneas/lean/Fizzbuzz.lean.
# With --check, regenerates into a temporary directory and fails if the
# committed file differs (the committed file must be exactly Aeneas' output).
set -euo pipefail
cd "$(dirname "$0")/.."
T="$PWD/.tools/aeneas"
[ -x "$T/aeneas" ] || { echo "UNSUPPORTED: Aeneas not installed (run make setup)"; exit 3; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
( cd implementation/rust && "$T/charon" cargo --preset=aeneas \
    --start-from crate::classify::classify \
    --start-from crate::sequence::sequence \
    --start-from crate::sequence::Generator \
    --dest-file "$work/fizzbuzz.llbc" -- --lib )
"$T/aeneas" -backend lean -namespace fizzbuzz -loops-to-rec -abort-on-error \
  -no-progress-bar -dest "$work/lean" "$work/fizzbuzz.llbc"
if [ "${1:-}" = "--check" ]; then
  if diff -u verification/aeneas/lean/Fizzbuzz.lean "$work/lean/Fizzbuzz.lean"; then
    echo "PASS: committed Fizzbuzz.lean is identical to fresh Aeneas output"
  else
    echo "FAIL: committed Fizzbuzz.lean differs from fresh Aeneas output"; exit 1
  fi
else
  cp "$work/lean/Fizzbuzz.lean" verification/aeneas/lean/Fizzbuzz.lean
  echo "wrote verification/aeneas/lean/Fizzbuzz.lean"
fi
