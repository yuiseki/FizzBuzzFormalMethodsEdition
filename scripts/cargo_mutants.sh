#!/usr/bin/env bash
# Generated mutants (cargo-mutants) of the `fizzbuzz` crate, judged by every
# test suite in the workspace: unit/CLI tests, Proptest, Quint Connect MBT.
# Formal verifiers are not run here; see tests/mutation for those.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CM="$ROOT/.tools/bin/cargo-mutants"
[ -x "$CM" ] || { echo "UNSUPPORTED: cargo-mutants not installed (make setup)"; exit 3; }
export PATH="$ROOT/.tools/bin:$PATH"     # quint, for the MBT suite
export ASDF_RUST_VERSION="${ASDF_RUST_VERSION:-stable}"  # cargo-mutants builds in a temp copy
out="$ROOT/reports/latest/cargo-mutants"
mkdir -p "$out"
cd "$ROOT"
"$CM" mutants --package fizzbuzz --test-workspace=true --output "$out" --timeout 300 "$@"
code=$?
# cargo-mutants exits 2 when some mutants were missed: that is a finding, not a tool failure.
echo "cargo-mutants exit code: $code (0: all caught, 2: some missed, 3: timeouts, other: error)"
[ $code -eq 0 ] || [ $code -eq 2 ] || [ $code -eq 3 ] || exit 1
