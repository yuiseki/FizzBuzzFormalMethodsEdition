#!/usr/bin/env bash
# Bit-precise bounded model checking of the Rust implementation with Kani.
#   scripts/kani.sh [HARNESS]   (default: all harnesses)
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
K="$ROOT/.tools/kani-cli/bin/cargo-kani"
[ -x "$K" ] || { echo "UNSUPPORTED: Kani not installed (make setup)"; exit 3; }
export RUSTUP_HOME="${RUSTUP_HOME:-$(rustup show home)}"
export KANI_HOME="$ROOT/.tools/kani-home"
cd "$ROOT/verification/kani"
args=(--output-format terse)
[ -n "${1:-}" ] && args+=(--harness "$1")
"$K" "${args[@]}"
