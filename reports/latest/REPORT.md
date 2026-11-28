# Verification report

- Overall: **PASS**
- Commit: `4915e64a6487c3956769783d7fb9e10504fff558` (working tree had uncommitted changes)
- Generated: 2026-11-28T05:12:26+00:00 on Linux x86_64
- Status counts: PASS 19

## Tools

| tool | version |
|---|---|
| LEAN_TOOLCHAIN | leanprover/lean4:v4.36.0 |
| MATHLIB_REV | v4.36.0 |
| RUST_STABLE | 1.89.0 |
| AENEAS_TAG | nightly-2026.11.27-0c19cd5 |
| AENEAS_COMMIT | 0c19cd5bff9298565362c6ca9c4f48a29033a0e9 |
| CHARON_RUST | nightly-2026-11-25 |
| VERUS_TAG | release/0.2026.11.22.1ce6a59 |
| VERUS_VERSION | 0.2026.11.22.1ce6a59 |
| VERUS_RUST | 1.100.0 |
| KANI_VERSION | 0.68.0 |
| KANI_RUST | nightly-2026-08-21 |
| QUINT_VERSION | v0.35.0 |
| APALACHE_VERSION | v0.63.0 |
| TLA_TOOLS_VERSION | v1.8.0 |
| CARGO_MUTANTS_VERSION | v27.1.0 |
| JAVA_MIN | 17 |

## Checks

| id | status | tool | version | property | scope | assumptions | time (s) | log |
|---|---|---|---|---|---|---|---|---|
| build.fmt | PASS | rustfmt | 1.89.0 | code is rustfmt-formatted | workspace | - | 0.1 | logs/build.fmt.log |
| build.cargo | PASS | rustc | 1.89.0 | builds with no warnings | workspace | - | 1.2 | logs/build.cargo.log |
| build.clippy | PASS | clippy | 1.89.0 | no clippy warnings | workspace | - | 0.4 | logs/build.clippy.log |
| build.no_unsafe | PASS | grep | - | no 'unsafe' in the implementation | implementation/rust/src | - | 0.0 | logs/build.no_unsafe.log |
| test.unit | PASS | cargo-test | 1.89.0 | R1-R4 examples; CLI exit codes and output | examples | - | 0.2 | logs/test.unit.log |
| test.proptest | PASS | proptest | 1.9.0 | R1-R5 properties vs independent oracles | random: 4096 cases per property | - | 0.8 | logs/test.proptest.log |
| test.mbt | PASS | quint-connect | 0.1.2 / quint v0.35.0 | implementation replays model traces (state equality per step) | 300 random traces, N<=30, <=70 steps | trace generator = Quint simulator | 33.1 | logs/test.mbt.log |
| prove.lean | PASS | lean | leanprover/lean4:v4.36.0 / mathlib v4.36.0 | all Lean theorems (spec, examples, Aeneas refinement) | unbounded (all naturals / all u64) | Lean kernel; Aeneas translation faithful | 14.6 | logs/prove.lean.log |
| prove.axioms | PASS | lean | leanprover/lean4:v4.36.0 | theorems use only propext, Classical.choice, Quot.sound; no sorry | 26 main theorems | - | 33.6 | logs/prove.axioms.log |
| prove.aeneas_drift | PASS | aeneas | nightly-2026.11.27-0c19cd5 | committed Lean model == fresh Charon/Aeneas output of current Rust | classify, Generator, sequence | Charon/Aeneas | 1.2 | logs/prove.aeneas_drift.log |
| mc.typecheck | PASS | quint | v0.35.0 | model is well-typed | spec/quint | - | 0.7 | logs/mc.typecheck.log |
| mc.simulate | PASS | quint | v0.35.0 | safety (8 invariants) | random simulation: 2000 traces, MAX_N=30, 70 steps | - | 16.6 | logs/mc.simulate.log |
| mc.apalache.safety | PASS | apalache | v0.63.0 | safety (8 invariants) | bounded: every execution of <=33 steps, all N<=15 (covers all reachable states) | - | 17.4 | logs/mc.apalache.safety.log |
| mc.tlc.safety | PASS | tlc | v1.8.0 | safety (8 invariants) and deadlock freedom | exhaustive: all reachable states, all N<=30 | - | 4.6 | logs/mc.tlc.safety.log |
| mc.tlc.termination | PASS | tlc | v1.8.0 | eventually Done | exhaustive: all behaviors, all N<=30 | weak fairness of step | 4.4 | logs/mc.tlc.termination.log |
| mc.tlc.every_number | PASS | tlc | v1.8.0 | every k in 1..N is eventually output at position k | exhaustive: all behaviors, all N<=30 | weak fairness of step | 6.3 | logs/mc.tlc.every_number.log |
| mc.tlc.no_fairness_control | PASS | tlc | v1.8.0 | NEGATIVE CONTROL: termination without fairness must be violated | exhaustive, all N<=30 | no fairness | 4.5 | logs/mc.tlc.no_fairness_control.log |
| impl.verus | PASS | verus | 0.2026.11.22.1ce6a59 | classify meets R1; step/sequence meet R3; no overflow/panic; loop terminates | unbounded (all u64 inputs) | Verus/Z3; vstd specs of Vec | 0.9 | logs/impl.verus.log |
| impl.kani | PASS | kani | 0.68.0 (CBMC 6.11.0) | R1 for all u64; step for all states; boundaries; no overflow/panic | 8 harnesses; 2 bounded (n<=6 unwind 8; n<1000 unwind 5) | CBMC; harness assumption current<=limit | 98.8 | logs/impl.kani.log |

## Unresolved proof obligations

UNKNOWN: the axiom audit did not run or did not pass.

## Counterexamples

- `mc.tlc.no_fairness_control`: TLC's counterexample to termination without fairness (infinite stuttering) is in its log. This is the expected outcome of a negative control.

## Trusted computing base

See [TRUSTED_COMPUTING_BASE.md](../../TRUSTED_COMPUTING_BASE.md). A PASS here means the listed tools accepted the listed properties within the listed scopes, under the listed assumptions; it does not extend beyond them.
