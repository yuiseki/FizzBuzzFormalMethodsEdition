#!/usr/bin/env bash
# Run one stage of the verification pipeline and record every result.
#   scripts/stage.sh build|test|prove|model-check|verify-impl
# `make verify` runs all stages, then scripts/report.py.
set -uo pipefail
source "$(dirname "$0")/lib.sh"
Q="$TOOLS/bin/quint"; SPEC=spec/quint/fizzbuzz.qnt
APV="${APALACHE_VERSION#v}"
fail=0
c() { run_check "$@" || fail=1; }

case "${1:-}" in
build)
  c build.fmt rustfmt "$RUST_STABLE" "code is rustfmt-formatted" "workspace" "-" -- cargo fmt --all -- --check
  c build.cargo rustc "$RUST_STABLE" "builds with no warnings" "workspace" "-" -- env RUSTFLAGS=-Dwarnings cargo build --workspace --all-targets
  c build.clippy clippy "$RUST_STABLE" "no clippy warnings" "workspace" "-" -- cargo clippy --workspace --all-targets -- -D warnings
  c build.rustdoc rustdoc "$RUST_STABLE" "API documentation builds; no broken intra-doc links" "fizzbuzz crate" "-" -- env RUSTDOCFLAGS=-Dwarnings cargo doc -p fizzbuzz --no-deps
  c build.mutants_apply python3 "-" "every mutant in tests/mutation applies exactly once" "mutants.json" "-" -- python3 tests/mutation/run.py --check-applicable
  c build.no_unsafe grep "-" "no 'unsafe' in the implementation" "implementation/rust/src" "-" -- bash -c '! grep -rn "unsafe" implementation/rust/src --include=*.rs | grep -v "unsafe_code"'
  ;;
test)
  c test.unit cargo-test "$RUST_STABLE" "R1-R4 examples; CLI exit codes and output" "examples" "-" -- scripts/unit.sh
  c test.proptest proptest "1.9.0" "R1-R5 properties vs independent oracles" "random: 4096 cases per property" "-" -- scripts/proptest.sh
  c test.mbt quint-connect "0.1.2 / quint $QUINT_VERSION" "implementation replays model traces (state equality per step)" "300 random traces, N<=30, <=70 steps" "trace generator = Quint simulator" -- scripts/mbt.sh
  ;;
prove)
  c prove.lean lean "$LEAN_TOOLCHAIN / mathlib $MATHLIB_REV" "all Lean theorems (spec, examples, Aeneas refinement)" "unbounded (all naturals / all u64)" "Lean kernel; Aeneas translation faithful" -- scripts/lean_build.sh
  c prove.axioms lean "$LEAN_TOOLCHAIN" "theorems use only propext, Classical.choice, Quot.sound; no sorry" "26 main theorems" "-" -- scripts/axiom_audit.sh
  c prove.aeneas_drift aeneas "$AENEAS_TAG" "committed Lean model == fresh Charon/Aeneas output of current Rust" "classify, Generator, sequence" "Charon/Aeneas" -- scripts/aeneas_extract.sh --check
  ;;
model-check)
  c mc.typecheck quint "$QUINT_VERSION" "model is well-typed" "spec/quint" "-" -- "$Q" typecheck "$SPEC"
  c mc.simulate quint "$QUINT_VERSION" "safety (8 invariants)" "random simulation: 2000 traces, MAX_N=30, 70 steps" "-" -- "$Q" run --main fizzbuzz_30 --invariant safety --max-steps 70 --max-samples 2000 --seed 0x2a "$SPEC"
  c mc.apalache.safety apalache "$APALACHE_VERSION" "safety (8 invariants)" "bounded: every execution of <=33 steps, all N<=15 (covers all reachable states)" "-" -- bash -c "cd spec/quint && '$Q' verify --main fizzbuzz_15 --invariant safety --max-steps 33 --apalache-version $APV fizzbuzz.qnt"
  c mc.tlc.safety tlc "$TLA_TOOLS_VERSION" "safety (8 invariants) and deadlock freedom" "exhaustive: all reachable states, all N<=30" "-" -- scripts/tlc_check.sh "$SPEC" fizzbuzz_30 invariant safety
  c mc.tlc.termination tlc "$TLA_TOOLS_VERSION" "eventually Done" "exhaustive: all behaviors, all N<=30" "weak fairness of step" -- scripts/tlc_check.sh "$SPEC" fizzbuzz_30 property termination
  c mc.tlc.every_number tlc "$TLA_TOOLS_VERSION" "every k in 1..N is eventually output at position k" "exhaustive: all behaviors, all N<=30" "weak fairness of step" -- scripts/tlc_check.sh "$SPEC" fizzbuzz_30 property everyNumberOutput
  EXPECT=fail EXPECT_PATTERN="terminationWithoutFairness was violated" \
  c mc.tlc.no_fairness_control tlc "$TLA_TOOLS_VERSION" "NEGATIVE CONTROL: termination without fairness must be violated" "exhaustive, all N<=30" "no fairness" -- scripts/tlc_check.sh "$SPEC" fizzbuzz_30 property terminationWithoutFairness
  ;;
verify-impl)
  c impl.verus verus "$VERUS_VERSION" "classify meets R1; step/sequence meet R3; no overflow/panic; loop terminates" "unbounded (all u64 inputs)" "Verus/Z3; vstd specs of Vec" -- scripts/verus.sh
  c impl.kani kani "$KANI_VERSION (CBMC 6.11.0)" "R1 for all u64; step for all states; boundaries; no overflow/panic" "8 harnesses; 2 bounded (n<=6 unwind 8; n<1000 unwind 5)" "CBMC; harness assumption current<=limit" -- scripts/kani.sh
  ;;
*) echo "usage: $0 build|test|prove|model-check|verify-impl"; exit 2;;
esac
exit $fail
