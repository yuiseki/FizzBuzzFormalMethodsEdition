#!/usr/bin/env bash
# Example-based tests of the library and the command line binary.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
cargo test -p fizzbuzz
