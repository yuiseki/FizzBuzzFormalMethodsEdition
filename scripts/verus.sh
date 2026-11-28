#!/usr/bin/env bash
# Deductive verification of the shared Rust sources with Verus.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/toolchain.env"
V="$ROOT/.tools/verus/verus-x86-linux/verus"
[ -x "$V" ] || { echo "UNSUPPORTED: Verus not installed (make setup)"; exit 3; }
export RUSTUP_HOME="${RUSTUP_HOME:-$(rustup show home)}"
cd "$ROOT/verification/verus"
out=$("$V" main.rs 2>&1); code=$?
echo "$out"
# Success requires the explicit summary line with 0 errors.
[ $code -eq 0 ] && echo "$out" | grep -qE "verification results:: [0-9]+ verified, 0 errors"
