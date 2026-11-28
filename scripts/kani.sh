#!/usr/bin/env bash
# Bit-precise bounded model checking of the Rust implementation with Kani.
#   scripts/kani.sh [HARNESS [EXTRA_KANI_ARGS...]]   (default: all harnesses)
#   e.g. scripts/kani.sh harnesses::classify_correct_for_all_u64 -Z concrete-playback --concrete-playback=print
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/.tools/kani-cli/bin/cargo-kani"
[ -x "$K" ] || { echo "UNSUPPORTED: Kani not installed (make setup)"; exit 3; }
export RUSTUP_HOME="${RUSTUP_HOME:-$(rustup show home)}"
export KANI_HOME="$ROOT/.tools/kani-home"
cd "$ROOT/verification/kani"
args=(--output-format terse)
if [ -n "${1:-}" ]; then args+=(--harness "$1"); shift; fi
"$K" "${args[@]}" "$@"
