# Trusted Computing Base

Every guarantee in this repository is relative to components that are
trusted, not verified. This file lists them, per verification method, with
the exact versions pinned in [scripts/toolchain.env](scripts/toolchain.env).
If one of these components is wrong, the corresponding guarantee may be void.

## Shared by every method

| component | why it is trusted |
|---|---|
| The requirements in [SPECIFICATION.md](SPECIFICATION.md) and their formal transcriptions | A proof only shows that the code meets the *formal* statement. Whether `FizzBuzzSpec.classify`, the Quint invariants, the Verus `ensures` clauses and the Kani/Proptest oracles say what SPECIFICATION.md says is checked by human review (and partly by cross-checks between methods), not by a machine. |
| Hardware, operating system, file system | All tools run on them. |
| The scripts in `scripts/` and `tests/mutation/run.py` | They decide PASS/FAIL from exit codes and output. Mitigations: statuses are derived only from exit codes and explicit success lines; a negative control (`mc.tlc.no_fairness_control`) must fail; the mutation runner aborts unless its baseline passes, and counts a failure as a detection only when the tool's own violation report is in the log; the comment-aware check for `sorry`/`axiom` (`scripts/lean/forbidden_tokens.py`) has a positive control recorded in its commit. Rationale for each: [scripts/README.md](scripts/README.md). |

## Lean 4 proofs (`spec/lean`, `verification/aeneas/proofs`)

| component | version | role |
|---|---|---|
| Lean 4 kernel | v4.36.0 | Checks every proof term. |
| Lean axioms `propext`, `Classical.choice`, `Quot.sound` | — | The only axioms used (audited by `scripts/axiom_audit.sh`). No `sorry`, `admit`, `native_decide` or user axioms. |
| Mathlib definitions | v4.36.0 | The statements use `ℕ`, `∣`, `Finset`, `List`. Their *proofs* are checked by the kernel; trusting Mathlib means trusting that these definitions mean the usual thing. |
| `lake` | bundled with Lean | Builds the files; does not affect soundness beyond choosing which files are checked. `lake build` building all three libraries is part of the check. |

## Aeneas: Rust implementation → Lean (`verification/aeneas`)

The Lean theorem `implementation_correctness` is about the **Lean model**
`verification/aeneas/lean/Fizzbuzz.lean`, not about the Rust source or the
compiled binary. The link from Rust to that model is trusted:

| component | version | role |
|---|---|---|
| Charon | 0.1.329 (bundled with Aeneas `nightly-2026.11.27-0c19cd5`), rustc `nightly-2026-11-25` | Extracts MIR of `classify`, `Generator::{new, step}`, `sequence` into LLBC. |
| Aeneas translation | `nightly-2026.11.27-0c19cd5` (commit `0c19cd5b…`) | Translates LLBC into a pure functional Lean model (`-loops-to-rec`: loops become recursive functions). |
| Aeneas Lean library | same commit | Models of `u64` arithmetic (`%`, `+` fail on overflow / division by zero), `Vec::push` (fails above `Usize.max`), `Result`, the `⦃ ⦄` triple (total correctness). |
| Drift check | `scripts/aeneas_extract.sh --check` | Ensures the committed model is byte-identical to a fresh translation of the current Rust code. It does not make the translation itself trusted-free. |

Not covered by Aeneas: `render.rs`, `cli.rs`, `main.rs` (strings, formatting and I/O are outside the translated subset used here).

## Verus (`verification/verus`)

| component | version | role |
|---|---|---|
| Verus (`rust_verify`, VIR, `vstd`) | 0.2026.11.22.1ce6a59, rustc 1.100.0 | Generates verification conditions from the shared Rust files and their `verus_spec` annotations; `vstd` provides the specifications of `Vec`. |
| Z3 | 4.16.0 (bundled with Verus) | Discharges the verification conditions. |

Verus "only examines Rust code that the developer explicitly indicates should
be verified" (Verus guide, *Verus guarantees*). Opted in: `Classification`,
`classify`, `Generator`, `Generator::{new, step}`, `sequence`. Not examined:
`render.rs`, `cli.rs`, `main.rs`.

## Kani (`verification/kani`)

| component | version | role |
|---|---|---|
| `kani-compiler`, `kani-driver` | 0.68.0, rustc `nightly-2026-08-21` | Compile Rust (including the parts of `std` reached) to CBMC's goto programs. |
| CBMC | 6.11.0 | Bit-precise symbolic execution; checks assertions, overflow, panics, UB. |
| SAT solver | CaDiCaL (Kani's default when no `--solver` is given; linked into CBMC) | Decides the resulting formulas. |
| Harness assumptions | — | `step_safe_and_correct_for_all_states` assumes `current <= limit` (`kani::assume`). This is the generator's invariant: established by `Generator::new` (harness `new_establishes_invariant`) and preserved by `step` (same harness, and the Verus and Lean proofs). Bounded harnesses: `sequence_correct_up_to_6` (n ≤ 6, unwind 8), `render_number_below_1000` (n < 1000, unwind 5); unwinding assertions are enabled, so an insufficient bound fails rather than passing silently. |

## Quint, Apalache, TLC (`spec/quint`)

These check the **model**, not the Rust code.

| component | version | role |
|---|---|---|
| Quint (parser, type checker, simulator, `compile`) | v0.35.0 (Rust evaluator v0.8.0) | Type checking and random simulation; translation to TLA+ for Apalache and TLC. |
| Apalache | 0.63.0 (Z3 bundled in its jar) | Bounded symbolic model checking. |
| TLC (`tla2tools.jar`) | v1.8.0 | Explicit-state model checking with the TLA+ that `quint compile` produces; `Apalache.tla` and `Variants.tla` are taken from the Apalache 0.63.0 distribution. |

## Tests

| component | version | role |
|---|---|---|
| rustc / std | 1.89.0 | Compiles and runs the tests and the shipped binary. The shipped binary is compiled by this compiler, which is **not** the compiler used by Charon (nightly-2026-11-25), Verus (1.100.0) or Kani (nightly-2026-08-21). All source-level verification assumes these compilers agree on the semantics of the (small, stable) language subset used. |
| Proptest | 1.9.0 | Random input generation and shrinking. |
| quint-connect | 0.1.2 | Generates traces with the Quint simulator and replays them through `tests/model_based`. The model ↔ implementation correspondence in that driver is trusted (it is reviewed; the mutation experiment shows it detects the `Generator` mutants M01–M04, M09, M10 and every model mutant, and cannot see `sequence()`, `render` or CLI mutants, which it does not drive). |
| cargo-mutants | 27.1.0 | Generates mutants for the test suites. |

## Not trusted, because verified

- The classification logic (`classify`) and the generator (`Generator::step`,
  `sequence`): proved against the mathematical specification (Lean via
  Aeneas), verified against annotations (Verus), model checked bit-precisely
  for all `u64` (Kani).
- The mathematical facts (exhaustiveness, periodicity, counts): proved in Lean.
