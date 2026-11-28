# ADR 0004: In the Quint model, N is chosen nondeterministically

Status: accepted (2026-11-28)

## Context

With `N` as a constant the model is deterministic: one behavior per `N`,
so "exhaustive" model checking explores a single path.

## Decision

The constant is `MAX_N`; the state variable `limit` is chosen in `init`
from `0..MAX_N`. One model-checking run covers every `N ≤ MAX_N`.

## Consequences

- TLC on `fizzbuzz_30` explores every reachable state for all 31 values of N.
- Quint Connect traces start from different `N` (the `init` action's
  nondeterministic choice `n` is passed to the driver).
- Variables of a flattened instance carry its module path
  (`fizzbuzz_mbt::fizzbuzz::current`), so the model-based test driver uses
  one dedicated instance `fizzbuzz_mbt` and renames its fields accordingly.
