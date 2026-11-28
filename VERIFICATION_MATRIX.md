# Verification Matrix

## 1. Properties × methods

Cells give the kind of evidence (see ASSURANCE_CASE.md): **P** proof,
**S** symbolic check over all values of a machine type, **E** exhaustive
model checking of a finite instance, **B** bounded check, **T** test,
**—** not covered. "model" means the property is checked on the Quint model,
not on the Rust code.

| property | Lean spec | Lean ↔ Aeneas model | Verus | Kani | TLC | Apalache | Proptest | Quint Connect | unit/CLI |
|---|---|---|---|---|---|---|---|---|---|
| R1 classification rule | P | P (all `u64`) | P (all `u64`) | S (all `u64`) | E model | B model | T | T | T |
| R1 exhaustive / exclusive / deterministic | P | (by refinement) | — | — | — | — | — | — | — |
| R1.4 tag period 15, least period | P | — | — | — | — | — | T | — | — |
| R2 rendering | P (spec only, not linked to Rust) | — | — | S words, B numbers < 1000 | — | — | T | — | T |
| R3 sequence length and elements | P | P (`n ≤ Usize.max`) | P | B (n ≤ 6) | E model | B model | T (n < 3000) | T (N ≤ 30) | T |
| R3 no duplicates / in order / none missing / in range | P (follows from elements) | P | P | B (n ≤ 6) | E model | B model | T | T | T |
| R3 written output never modified | — | — | — | — | E model | B model | — | T | — |
| R3.4 counts | P | — | — | — | — | — | T (n < 5000) | — | — |
| R4 CLI parsing, exit codes | — | — | — | — | — | — | T | — | T |
| R4.3 output format | P (spec only) | — | — | — | — | — | T (N < 2000) | — | T |
| R4.6 / R5 termination of the generator | — | P (total correctness) | P (`decreases`) | B | E model, under fairness | — | T | T | T |
| no transition after completion | — | P (`step` at `current = limit` returns `None`, state unchanged) | P | S | E model | B model | T | T | — |
| R5 no overflow / no panic | — | P (`U64` ops fail on overflow) | P | S | — | — | T | — | T |
| deadlock freedom | — | — | — | — | E model | — | — | — | — |

### Scopes and bounds, stated once

| method | scope |
|---|---|
| Lean | all naturals (spec); all `U64` values (refinement); `sequence` additionally requires `n ≤ Usize.max` (vector capacity) |
| Verus | all `u64`; only the opted-in items `Classification`, `classify`, `Generator`, `new`, `step`, `sequence` |
| Kani | loop-free harnesses: all `u64` / all `(current, limit)` with `current ≤ limit`; `sequence_correct_up_to_6`: n ≤ 6, unwind 8; `render_number_below_1000`: n < 1000, unwind 5; unwinding assertions on |
| TLC | instance `fizzbuzz_30`: every reachable state for every N ≤ 30 (and `fizzbuzz_15` in mutation runs) |
| Apalache | instance `fizzbuzz_15`, every execution of ≤ 33 steps (every reachable state of that instance); safety only, because Quint marks Apalache's temporal support as experimental (ADR 0003) |
| Quint simulation | 2000 random traces, MAX_N = 30, 70 steps, fixed seed |
| Proptest | 4096 random cases per property per run |
| Quint Connect | 300 random traces of `fizzbuzz_mbt` (N ≤ 30), ≤ 70 steps |

## 2. Mutation detection matrix

Which method detects which injected defect. How cells are decided, what
each mutant breaks, and why each miss happens: [tests/mutation/README.md](tests/mutation/README.md).
Commit `e65ae6a`, full run, 2026-11-28.

### Implementation mutants

| id | mutant | unit+cli tests | proptest | quint-connect MBT | kani | verus | aeneas+lean |
|---|---|---|---|---|---|---|---|
| BASE | BASELINE (no mutation; every method must pass) | missed | missed | missed | missed | missed | missed |
| M01 | 3/5 check order wrong (15 checked after 3) | DETECTED | DETECTED | DETECTED | DETECTED | DETECTED | DETECTED |
| M02 | multiples of 15 not handled | DETECTED | DETECTED | DETECTED | DETECTED | DETECTED | DETECTED |
| M03 | and/or confused (3 or 5 -> FizzBuzz) | DETECTED | DETECTED | DETECTED | DETECTED | DETECTED | DETECTED |
| M04 | off-by-one loop bound (<= instead of <) | DETECTED | DETECTED (timeout) | DETECTED | DETECTED | DETECTED | DETECTED |
| M05 | integer overflow ((n + 15) % 15) | missed | missed | missed | DETECTED | DETECTED | DETECTED |
| M06 | duplicated output (first element pushed twice) | missed | DETECTED | missed | DETECTED | DETECTED | DETECTED |
| M07 | missing output (7 skipped) | missed | DETECTED | missed | inconclusive (killed: resource limit) | DETECTED | DETECTED |
| M08 | reversed output order | missed | DETECTED | missed | DETECTED | DETECTED | DETECTED |
| M09 | premature termination (stops at N-1) | DETECTED | DETECTED | DETECTED | DETECTED | DETECTED | DETECTED |
| M10 | non-termination (counter stalls at 3) | DETECTED (timeout) | inconclusive (killed: resource limit) | DETECTED | DETECTED | DETECTED | DETECTED |
| M11 | rendering: numbers zero-padded to 2 digits | DETECTED | DETECTED | missed | DETECTED | missed | missed |
| M12 | CLI: '+' sign accepted | DETECTED | missed | missed | missed | missed | missed |
| M13 | CLI: last line has no newline | DETECTED | DETECTED | missed | missed | missed | missed |
| E01 | EQUIVALENT control: % 15 rewritten as % 3 && % 5 | missed | missed | missed | missed | missed | DETECTED |

### Model mutants

| id | mutant | quint typecheck | quint simulation | apalache (bounded, 33 steps) | tlc safety | tlc termination | tlc every number output | quint-connect MBT (vs correct Rust) |
|---|---|---|---|---|---|---|---|---|
| BASE | BASELINE (no mutation; every method must pass) | missed | missed | missed | missed | missed | missed | missed |
| Q01 | wrong classification (Fizz and Buzz swapped) | missed | missed | missed | missed | missed | missed | DETECTED |
| Q02 | duplicated output (emit keeps the pending line) | missed | DETECTED | DETECTED: progressConsistent | DETECTED | missed | DETECTED | DETECTED |
| Q03 | missing output (3 skipped) | missed | DETECTED | DETECTED: progressConsistent | DETECTED | missed | DETECTED | DETECTED |
| Q04 | reversed order (prepend) | missed | DETECTED | DETECTED: ascendingOrder, outputImmutable | DETECTED | missed | DETECTED | DETECTED |
| Q05 | written line modified (last line overwritten) | missed | DETECTED | DETECTED: ascendingOrder, noDuplicates, outputImmutable | DETECTED | missed | missed | DETECTED |
| Q06 | premature completion (finish allowed at N-1) | missed | DETECTED | DETECTED: completeOnDone | DETECTED | missed | DETECTED | DETECTED |
| Q07 | transition after completion (Done restarts) | missed | DETECTED | DETECTED: noTransitionAfterDone | DETECTED | missed | missed | DETECTED |
| Q08 | non-termination (an action that changes state but makes no progress) | missed | missed | inconclusive (timeout) | missed | DETECTED | DETECTED | DETECTED |
| Q09 | out-of-range number (N + 1 processed) | missed | DETECTED | DETECTED: progressConsistent | DETECTED | DETECTED (deadlock) | DETECTED (deadlock) | DETECTED |

### Detection counts (non-equivalent mutants)

These numbers depend entirely on which defects were chosen by hand; they are
not a ranking of methods. A method's misses are informative only together
with the reason (tests/mutation/README.md): Verus and Aeneas miss M11–M13
because they never read `render.rs`/`cli.rs`, not because they are weaker.
Every mutant is well typed by construction, so the Quint type checker
detecting nothing is expected.

| method | detected | missed | inconclusive |
|---|---|---|---|
| unit+cli tests | 9 | 4 | 0 |
| proptest | 10 | 2 | 1 |
| quint-connect MBT | 6 | 7 | 0 |
| kani | 10 | 2 | 1 |
| verus | 10 | 3 | 0 |
| aeneas+lean | 10 | 3 | 0 |

(13 implementation mutants; E01 excluded. Model mutants:)

| method | detected | missed | inconclusive |
|---|---|---|---|
| quint typecheck | 0 | 9 | 0 |
| quint simulation | 7 | 2 | 0 |
| apalache (bounded, 33 steps) | 7 | 1 | 1 |
| tlc safety | 7 | 2 | 0 |
| tlc termination | 2 | 7 | 0 |
| tlc every number output | 6 | 3 | 0 |
| quint-connect MBT (vs correct Rust) | 9 | 0 | 0 |
