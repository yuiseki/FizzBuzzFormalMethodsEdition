#!/usr/bin/env bash
# Model-based testing: replay Quint traces against the implementation.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -x "$ROOT/.tools/bin/quint" ] || { echo "UNSUPPORTED: quint not installed (make setup)"; exit 3; }
export PATH="$ROOT/.tools/bin:$PATH"
cd "$ROOT"
cargo test -p fizzbuzz-model-based-tests -- --nocapture
