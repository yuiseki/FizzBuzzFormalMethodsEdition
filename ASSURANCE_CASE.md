# Assurance Case

This document states what is claimed about the FizzBuzz implementation, on
what evidence, under which assumptions, and what is **not** claimed. It is
meant to be checked by a third party: every piece of evidence names a file
and a command, and the status of every command is recorded by `make verify`
in `reports/latest/REPORT.md`.

## Kinds of evidence

| symbol | kind | strength |
|---|---|---|
| **P** | machine-checked proof, unbounded (Lean; Verus) | holds for every input in the stated domain, relative to the TCB |
| **E** | exhaustive model checking of a finite instance (TLC) | holds for every reachable state of that instance only |
| **B** | bounded symbolic checking (Apalache k steps; Kani with unwind bound) | holds for every execution within the bound only |
| **S** | symbolic checking without a bound (Kani on loop-free code over all `u64`) | holds for every value of the machine type, relative to CBMC |
| **T** | testing (examples, Proptest, Quint Connect, simulation) | holds for the executed cases only |
| **R** | human review | nothing machine-checked |

## Top-level claim

> **C0.** For every accepted input `N` (`0 ≤ N ≤ 2^64 − 1`), `fizzbuzz N`
> writes exactly the lines required by SPECIFICATION.md and exits 0; every
> invalid input is rejected with exit 2 and no output.

C0 is **not proved end to end.** It is argued from the sub-claims below. The
weakest links, in order:

1. The rendering and CLI layers (`render.rs`, `cli.rs`, `main.rs`) are tested
   (**T**), not verified (C4, C5).
2. The link from Rust source to the Lean model is the Aeneas/Charon
   translation, which is trusted, and the shipped binary is compiled by a
   different rustc than any verifier uses (TRUSTED_COMPUTING_BASE.md).
3. The formal statements are transcriptions of SPECIFICATION.md; their
   faithfulness is reviewed (**R**) and cross-checked by independent
   transcriptions agreeing with each other (Lean spec, Verus `ensures`,
   Kani/Proptest oracles, Quint `classifySpec`).

## Sub-claims and evidence

### C1. The mathematical specification is consistent and has the expected properties (R1, R3)

| property | evidence | kind |
|---|---|---|
| Fizz/Buzz/FizzBuzz/Number iff-characterisations | `fizz_iff`, `buzz_iff`, `fizzbuzz_iff` (with `15 ∣ n`), `number_iff` in `spec/lean/FizzBuzzSpec/Classification.lean` | P |
| exhaustive, exclusive, deterministic | `classification_exhaustive`, `classification_exclusive`, `classification_deterministic`, `classify_spec`, `spec_iff_eq_classify` | P |
| tag period 15, least positive period 15, every period a multiple of 15 | `classification_periodic`, `classification_minimal_period`, `tag_period_iff` (`Period.lean`) | P |
| the full result is not periodic | `output_not_periodic` | P |
| sequence length and elements | `sequence_length`, `sequence_correctness`, `sequence_spec` (`Sequence.lean`) | P |
| counts and their conservation | `fizz_count`, `buzz_count`, `fizzbuzz_count`, `number_count`, `count_conservation` | P |
| concrete output for N = 0 and N = 15 | `output_zero`, `FizzBuzzSpec.Examples.output_fifteen` | P |
| only standard axioms | `scripts/axiom_audit.sh` (26 theorems: `propext`, `Classical.choice`, `Quot.sound`) | P |

The specification classifies with `∣` and never mentions `15` or `%`; the
fact that "divisible by 3 and 5" is "divisible by 15" is the theorem
`dvd_three_and_five_iff`, so the spec and the implementation (`n % 15`) are
not the same definition.

### C2. The classification core is correct for every `u64` (R1, R5)

`classify` in `implementation/rust/src/classify.rs`.

| evidence | what exactly is established | kind |
|---|---|---|
| Lean `FizzBuzzRefinement.classify_correct` and `implementation_correctness` (first conjunct) | the Aeneas model of `classify` returns `ok c` (no panic, no failure) with `Spec n.val (abs c)` for every `n : U64` | P (relative to Aeneas) |
| Verus `classify` `ensures` (`verification/verus`, `scripts/verus.sh`) | the four iff-cases and `r == classify_spec(n)`; arithmetic is checked for overflow and division by zero | P (relative to Verus/Z3) |
| Kani `classify_correct_for_all_u64`, `classify_boundary_values` | equality with an independent oracle for all 2^64 inputs; no panic | S |
| Proptest `classification_matches_digit_oracle`, `number_carries_its_input` | agreement with a digit-sum / last-digit oracle on 4096 random `u64` per run | T |

### C3. The sequence generator is correct, terminates and never overflows (R3, R4.6, R5)

`Generator::{new, step}` and `sequence` in `sequence.rs`.

| evidence | what exactly is established | kind |
|---|---|---|
| Lean `step_correct` | from any state with `current ≤ limit`: limit unchanged, invariant preserved, advance by one with the specified classification, or report completion without change; no failure | P (relative to Aeneas) |
| Lean `sequence_correct`, `implementation_correctness` (second conjunct) | for every `n : U64` with `n ≤ Usize.max`, `sequence n` returns, without failure, exactly the specified sequence (termination included: Aeneas' triple is total correctness) | P (relative to Aeneas) |
| Verus `step` and `sequence` specifications | same properties; loop invariant and `decreases n - g.current` prove termination; no overflow | P (relative to Verus/Z3) |
| Kani `step_safe_and_correct_for_all_states`, `new_establishes_invariant`, `step_at_u64_max` | one step from every `(current, limit)` with `current ≤ limit` (assumed, the invariant); boundary at `u64::MAX` | S |
| Kani `sequence_correct_up_to_6` | whole sequence for `n ≤ 6` | B (unwind 8) |
| Proptest `sequence_elementwise` (n < 3000), `counts_match_proved_formulas` (n < 5000), `generator_near_u64_max` | | T |
| Quint Connect `replay_simulation_traces` | the implementation, driven step by step, has the same observable state as the model on 300 random traces (N ≤ 30) | T |

The `Usize.max` hypothesis concerns only the vector-returning `sequence`; the
CLI never builds the vector (it streams `Generator::step`).

### C4. Rendering is correct (R2)

| evidence | kind |
|---|---|
| Lean `render` and `output` define R2 mathematically (`Render.lean`); they are **not** connected to the Rust `render` | P (spec only) |
| Kani `render_words`; `render_number_below_1000` | S for the words; B for numbers < 1000 |
| Proptest `render_number_roundtrip` (random `u64`); `output_format` | T |

### C5. The command line interface behaves as specified (R4)

| evidence | kind |
|---|---|
| `implementation/rust/tests/cli.rs`: N = 15, N = 0, leading zeros, 11 kinds of invalid input (exit 2, empty stdout), `u64::MAX` accepted | T |
| Proptest `parse_accepts_decimal_u64`, `parse_rejects_out_of_range`, `parse_rejects_non_digits`, `parse_rejects_wrong_arity`, `output_format` | T |
| Write errors → exit 1 | R (code review of `main.rs`; not tested) |
| Output is streamed, memory independent of N (R5.4) | R (code review: `write_output` holds one `Generator`) |

### C6. The generation process, as a state machine, has the required safety and liveness properties

This is a claim about the **model** `spec/quint/fizzbuzz.qnt`, not about the
Rust code. The link to the code is C3's Quint Connect row (testing).

| property (invariant / temporal formula) | TLC `fizzbuzz_30` | Apalache `fizzbuzz_15`, 33 steps | simulation |
|---|---|---|---|
| no wrong classification written (`correctClassification`) | E | B | T |
| no number written twice (`noDuplicates`) | E | B | T |
| order never reversed (`ascendingOrder`) | E | B | T |
| written lines never changed (`outputImmutable`) | E | B | T |
| nothing outside 1..N (`inRange`) | E | B | T |
| on completion: N lines, none missing (`completeOnDone`) | E | B | T |
| no transition out of Done (`noTransitionAfterDone`) | E | B | T |
| deadlock freedom | E | — | — |
| termination, under weak fairness of `step` (`termination`) | E | — | — |
| every k ≤ N eventually written, under weak fairness (`everyNumberOutput`) | E | — | — |
| without fairness, termination fails (`terminationWithoutFairness`, negative control) | E (violated, as required) | — | — |

E covers every N ≤ 30; B covers every N ≤ 15 (33 steps reach every state of
that instance). Neither says anything about larger N; C1 and C3 do.

### C7. The verification machinery detects real defects

`tests/mutation` injects 14 implementation defects and 9 model defects and
runs every method on each. A cell counts as a detection only if the tool
itself reported a violated property; timeouts of checkers and resource-limit
kills are reported as inconclusive. A baseline run on the unmodified code
must pass first. Findings that matter for this assurance case
([tests/mutation/README.md](tests/mutation/README.md) has the details and
[VERIFICATION_MATRIX.md](VERIFICATION_MATRIX.md) the full matrix):

- Every classification defect (M01–M03) is detected by every method.
- An overflow that occurs only near `u64::MAX` (M05) is detected only by
  Kani, Verus and Aeneas+Lean; every test suite misses it. This is the
  concrete case for C2/C3 resting on proofs rather than tests.
- Rendering and CLI defects (M11–M13) are detected only by tests (and, for
  M11, Kani's bounded harness), consistent with C4/C5 being test evidence.
- A wrong model definition (Q01) is invisible to all model checkers, because
  the invariants reuse it, and is detected only by replaying the model
  against the code (Quint Connect). This is why C6 is about the model and
  the model ↔ code link is listed separately.
- The equivalent mutant E01 is missed by every behavioral method (no false
  alarms) and breaks the Aeneas+Lean proof script (proof maintenance cost,
  not a bug).

## What is not guaranteed

- That the compiled binary behaves like the source: no verifier checks the
  machine code, and the shipped binary is compiled with rustc 1.89.0 while the
  verifiers use other frontends.
- Rendering of numbers ≥ 1000 and the CLI layer beyond the tested cases.
- Behavior when standard output fails (exit 1 path is reviewed, not tested).
- Anything about the Quint model beyond the checked bounds.
- That the formal statements capture the intent of SPECIFICATION.md (review).
- Resource exhaustion: memory for `sequence` on huge N, or time for N near 2^64.

## Trusted components

See [TRUSTED_COMPUTING_BASE.md](TRUSTED_COMPUTING_BASE.md).

## Traceability: requirement → artifacts

| req | formal statement | implementation | evidence ids in `results.tsv` |
|---|---|---|---|
| R1.1–R1.3 | `FizzBuzzSpec.classify`, `Spec`, iff theorems; Verus `classify_spec`; Quint `classifySpec` | `classify.rs` | prove.lean, prove.axioms, prove.aeneas_drift, impl.verus, impl.kani, test.proptest, test.mbt, mc.* |
| R1.4 | `Period.lean` | `classify.rs` | prove.lean, test.proptest |
| R2 | `Render.lean` (spec only) | `render.rs` | impl.kani (bounded), test.proptest, test.unit |
| R3.1–R3.3 | `Sequence.lean`; Quint invariants | `sequence.rs` | prove.lean, impl.verus, impl.kani, test.proptest, test.mbt, mc.* |
| R3.4 | count theorems | `sequence.rs` | prove.lean, test.proptest |
| R4.1–R4.5 | — (no formal statement) | `cli.rs`, `main.rs` | test.unit, test.proptest |
| R4.6 | Lean total correctness; Verus `decreases`; Quint `termination` | `sequence.rs`, `cli.rs` | prove.lean, impl.verus, mc.tlc.termination |
| R5.1–R5.3 | `U64` in the Aeneas model; Verus/Kani overflow checks | `classify.rs`, `sequence.rs` | prove.lean, impl.verus, impl.kani, test.proptest |
| R5.4 | — | `cli.rs` | R |
