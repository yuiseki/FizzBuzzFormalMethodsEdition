# Mutation testing: verifying the verifiers

A green check is only evidence if the check *could* have been red. This
directory injects known defects (*mutants*) into the code and the model, runs
every verification method on each, and records who notices. It answers two
questions no single tool can answer about itself:

1. Does each method actually detect the defects it is supposed to detect?
2. Which defects does each method miss, and why?

Files: [`mutants.json`](mutants.json) (each mutant is an exact text
replacement that must apply exactly once; `make build` checks this) and
[`run.py`](run.py) (the runner; its design and the failures that shaped it
are in [ADR 0005](../../docs/adr/0005-mutation-runner.md)).

```sh
make mutation-quick   # one mutant per detection pattern (minutes)
make mutation-test    # everything (about 30 minutes with 3 jobs)
```

Results go to `reports/latest/mutation/` (tables, one log per check,
`results.jsonl` with one line per result; rerunning resumes).

## How a cell is decided

| cell | meaning |
|---|---|
| DETECTED | the method failed **and** its log contains the tool's own report of a violated property (a failing test, `VERIFICATION:- FAILED`, `N errors`, a Lean error, `[violation]`, `is violated`, …) |
| DETECTED (timeout) | a method that *runs* the code exceeded its time limit: the code did not terminate |
| missed | the method passed on the mutant |
| inconclusive (…) | the method could not decide: a model checker or prover ran out of time, a resource limit killed it, or the tool failed without reporting a violation |

The baseline row (no mutation) must be all "missed" or the run aborts.
"Inconclusive" is never counted as a detection: a solver that ran out of
memory has not found a bug.

## Equivalent mutants

E01 rewrites `n % 15 == 0` as `n % 3 == 0 && n % 5 == 0`. The program means
exactly the same thing; it is an *equivalent mutant*. A method that flags it
is not detecting a bug. It is the control that tells us which methods judge
behavior and which are sensitive to the shape of the code.

## Results

Commit and full tables: see the end of this file (copied from
`reports/latest/mutation/*.md` after the last full run).

### Implementation mutants: what each one breaks and who sees it

| id | defect | breaks | pattern |
|---|---|---|---|
| M01–M03 | wrong order of checks, missing 15 case, `&&`/`\|\|` confused | R1 | every method detects them: classification is what every method checks |
| M04 | loop bound `<=` instead of `<` | R3.1 (N+1 lines), R5.3 (overflow at `u64::MAX`) | every method; Proptest by timeout: in release builds the counter wraps at `u64::MAX` and the generator never stops |
| M05 | `(n + 15) % 15` | R5.3 (overflow) | **only the verifiers** (Kani, Verus, Aeneas+Lean). The overflow happens only for `n > u64::MAX − 15`; random sampling of 4096 `u64` values essentially never lands there, and the example and model-based tests use small numbers |
| M06–M08 | duplicate, missing, reversed element in `sequence()` | R3.2 | Proptest, Verus, Aeneas+Lean and (M06, M08) Kani. **Missed by the CLI tests and by Quint Connect**, which drive `Generator` and `write_output`, not `sequence()`: a method sees only the code it executes. Kani's harness for `sequence` is bounded to n ≤ 6, so it cannot see M07 (which skips 7) even in principle; in this run CBMC also exceeded the memory cap on it (inconclusive) |
| M09 | stops at N − 1 | R3.1 | every method |
| M10 | counter stalls at 3 | R4.6 (termination) | Verus (`decreases`, postcondition of `step`), Aeneas+Lean (`step_correct`), Kani (one step must advance), Quint Connect (state differs from the model), CLI tests (by timeout). Proptest: inconclusive, because the non-terminating `sequence()` filled the memory cap before the time limit |
| M11 | numbers zero-padded (`01`) | R2.2 | tests, and Kani's bounded `render` harness. **Not** Verus or Aeneas, which do not read `render.rs` |
| M12 | `+3` accepted | R4.5 | **only the CLI example test**, which contains `+3`. Proptest's random strings almost never consist of `+` and digits only; structured edge cases need examples |
| M13 | last line without `\n` | R4.3 | CLI tests and Proptest `output_format` |
| E01 | equivalent rewrite | nothing | every behavioral method misses it, as it should. **Aeneas+Lean fails**: the rewrite changes the generated Lean code (two remainders and a conjunction instead of one remainder), and the proof script of `classify_correct` no longer closes. That is not a bug report but the cost of a proof tied to the code's structure: refactorings need proof maintenance |

### Model mutants

| id | defect | pattern |
|---|---|---|
| Q01 | Fizz and Buzz swapped in the model's `classifySpec` | **no model checker sees it**: the invariant `correctClassification` uses the same function, so model and property are wrong together. Only replaying the model against the (correct) Rust code exposes it |
| Q02–Q07, Q09 | duplicate, missing, reordered, modified line; early completion; activity after Done; N + 1 processed | safety bugs: simulation, Apalache and TLC safety detect them, each reporting the violated invariant; TLC deadlock detection catches Q09 (the model gets stuck after N + 1) |
| Q08 | an action that changes state but makes no progress | a **liveness** bug: every safety check passes; among the model checkers only TLC's temporal properties detect it, and Apalache (safety only here) runs out of time (inconclusive). Quint Connect also fails, but for a different reason: the model now has an action (`idle`) with no counterpart in the implementation (`Unimplemented action idle`). An earlier version of this mutant changed no variable at all; TLC then rightly found no violation, because such a step is a *stutter*, which weak fairness ignores |

"tlc termination" misses most safety mutants: duplicating a line does not
stop the process from finishing. Each property detects what it states, and
nothing else.

## What the experiment says about the methods

- **No method detects everything.** The proofs miss what they do not read
  (`render`, `cli`), the tests miss what they rarely sample (M05) or do not
  execute (M06–M08 for the CLI tests and Quint Connect), and the model
  checkers miss what the model's own definitions get wrong (Q01).
- **Unbounded beats bounded where it applies.** Kani's loop-free harnesses
  catch every classification bug; its bounded `sequence` harness cannot see
  anything beyond n = 6.
- **Proofs are sensitive to code shape.** E01 shows that a refactoring can
  break a proof without breaking the program.
- **Passing is not proof.** Every test column contains "missed" for a real
  bug. A green test suite says the sampled behaviors were right.

## Results of the last full run

Commit `e65ae6a`, `python3 tests/mutation/run.py --mode full --jobs 3`,
2026-11-28. The same tables were obtained on the previous full run (commit
`1b8ebf3`, comments only differ), except for Q08, which was redesigned in
between.

### Implementation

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

### Model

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

