# Counterexamples

Small, real counterexamples produced by the tools in this repository, kept
because they teach something. Regenerate them with the commands given.

## 1. Liveness needs fairness (TLC)

`scripts/tlc_check.sh spec/quint/fizzbuzz.qnt fizzbuzz_15 property terminationWithoutFairness`

TLC reports `Temporal property ... terminationWithoutFairness was violated`.
The counterexample is a behavior that stops taking steps (stutters forever)
before reaching `Done`. Nothing in `Init /\ [][Next]_vars` forbids that; the
property `termination` holds only under `WF(step)`. See
`tlc_no_fairness.txt`.

## 2. Kani finds the extreme value (Kani concrete playback)

A deliberately false claim, "no `n > 20` is FizzBuzz", checked with
`-Z concrete-playback --concrete-playback=print`, is refuted by
`n = 18446744073709551615` (`u64::MAX`), which is divisible by 15
(`2^64 − 1 = 3 · 5 · 17 · 257 · 641 · 65537 · 6700417`). Solvers like extreme
values; tests rarely try them. See `kani_concrete_playback.txt`.

## 3. Model mutants (Apalache ITF traces)

`make mutation-test` stores one Apalache trace per detected model mutant in
`reports/latest/mutation/counterexamples/`. Copies of a few are kept here as
`Q*.itf.json` (Informal Trace Format, readable with `quint run --help`'s ITF
tools or any JSON viewer).
