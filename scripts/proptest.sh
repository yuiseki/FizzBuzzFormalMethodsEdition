#!/usr/bin/env bash
# Property-based tests (Proptest) of the specification.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
cargo test --release -p fizzbuzz-property-based-tests
