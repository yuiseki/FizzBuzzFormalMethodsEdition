---
name: quint-model-checking
description: Change the Quint state machine model, run simulation, Apalache and TLC, and analyse counterexamples. Use when editing spec/quint/fizzbuzz.qnt or when a model-check stage fails.
---

# Quint model checking

## Commands

| purpose | command | success |
|---|---|---|
| types | `.tools/bin/quint typecheck spec/quint/fizzbuzz.qnt` | exit 0 |
| simulation | `.tools/bin/quint run --main fizzbuzz_30 --invariant safety --max-steps 70 --max-samples 2000 spec/quint/fizzbuzz.qnt` | `[ok] No violation found` |
| Apalache (bounded) | `cd spec/quint && ../../.tools/bin/quint verify --main fizzbuzz_15 --invariant safety --max-steps 33 --apalache-version 0.63.0 fizzbuzz.qnt` | `[ok] No violation found` |
| TLC (exhaustive) | `scripts/tlc_check.sh spec/quint/fizzbuzz.qnt fizzbuzz_30 invariant safety` | `No error has been found` |
| TLC liveness | `scripts/tlc_check.sh spec/quint/fizzbuzz.qnt fizzbuzz_30 property termination` | same |

Run Apalache from `spec/quint` so that its `_apalache-out` stays there (gitignored).

## Rules for the model

- Every action in `step` must be named (Quint Connect cannot replay anonymous actions).
- Every action assigns every variable, including `limit` and the ghost
  variables `prevOutput`/`prevPhase`.
- Sum type variants take one argument: `Ready(Line)`, not `Ready(int, Classification)`.
- Liveness needs fairness; keep the assumption visible in the property
  (`fairness implies ...`) and keep the negative control
  `terminationWithoutFairness`, which TLC must report as violated.
- If you add a variable that the Rust driver can observe, add it to
  `ObservableState` in `tests/model_based/tests/quint_connect.rs`.

## Bounds and what they mean

- TLC on `fizzbuzz_30`: all reachable states for every N ≤ 30. Nothing about N > 30.
- Apalache with 33 steps on `fizzbuzz_15`: every execution up to 33 steps; the
  longest path to `Done` for N ≤ 15 is 31 steps, so this covers all reachable
  states of that instance. Nothing about N > 15.
- Neither says anything about the Rust code; that link is Quint Connect (a test).

## Analysing a counterexample

1. Apalache prints the violated invariants after `[violation]` as `❌ name`
   and writes the trace to `_apalache-out/**/violation1.itf.json`.
2. TLC prints the behavior after `Error: The following behavior constitutes a counter-example`.
3. Reproduce with simulation: `quint run --invariant <name> --seed <seed>`.
4. Decide which side is wrong: the model, the invariant, or the requirement.
   Fix the model if it is wrong; change an invariant only if it misstates
   SPECIFICATION.md, and say so in the commit message.
5. Keep minimal counterexamples worth teaching in `counterexamples/`.
