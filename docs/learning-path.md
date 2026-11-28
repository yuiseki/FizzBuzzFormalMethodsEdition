# Learning path: one program, many kinds of evidence

This guide walks through the repository in an order that builds intuition:
each step answers a question the previous one could not. Every command below
is one that `make verify` runs.

## 0. The program

```rust
pub fn classify(n: u64) -> Classification {
    if n % 15 == 0 {
        Classification::FizzBuzz
    } else if n % 3 == 0 {
        Classification::Fizz
    } else if n % 5 == 0 {
        Classification::Buzz
    } else {
        Classification::Number(n)
    }
}
```

`Generator::step` walks `current` from 0 to `limit`, returning one
classification per call. The CLI renders each one and prints it.

## 1. Tests: "does it work on the cases I tried?"

`scripts/unit.sh` runs examples; `scripts/proptest.sh` runs properties on
thousands of random inputs. The oracles are deliberately *different* from
the code: divisibility by 3 is decided by the digit sum, by 5 by the last
digit. A test whose oracle copies the implementation proves nothing.

What tests cannot do: say anything about the 2^64 − 4096 inputs they did not
try. In the mutation experiment, Proptest misses nothing here only because
FizzBuzz bugs tend to show up on many inputs; that is luck, not a guarantee.

## 2. Specification: "what does *correct* even mean?"

`spec/lean/FizzBuzzSpec/Classification.lean` defines the requirement over the
mathematical naturals with the divisibility relation `∣`. Two choices matter:

- The result is an algebraic data type, not a string. "Fizz" as text is a
  rendering concern (`Render.lean`), so a typo in a string cannot hide a
  logic error and vice versa.
- The specification never says `15`. The implementation does. The bridge is a
  theorem (`fizzbuzz_iff : classify n = .fizzBuzz ↔ 15 ∣ n`), so the proof
  that the code meets the spec is not "the same definition twice".

Then prove facts *about the specification* (Sequence.lean, Period.lean):
counts (`⌊N/3⌋ − ⌊N/15⌋` Fizz...), conservation, and periodicity. Note the
difference between the tag sequence (period 15, and every period is a
multiple of 15) and the full output (not periodic at all, because `Number n`
carries `n`). Confusing the two is a classic specification bug.

`scripts/axiom_audit.sh` prints `#print axioms` for every main theorem and
fails if anything beyond Lean's three standard axioms appears.

## 3. Connecting code to the spec: Aeneas

`scripts/aeneas_extract.sh` runs Charon (Rust MIR → LLBC) and Aeneas (LLBC →
Lean) on the very same Rust file. Read `verification/aeneas/lean/Fizzbuzz.lean`:
every `%` and `+` returns a `Result`, because in Rust they can panic or
overflow. `verification/aeneas/proofs/FizzBuzzRefinement/Correctness.lean`
proves that the generated functions return `ok` (never fail) with the value the
specification demands, for every `u64`. The loop is proved by induction on
the number of remaining iterations.

What this does *not* give: a guarantee about the binary. The translation is
trusted (TRUSTED_COMPUTING_BASE.md).

## 4. Deductive verification in the code: Verus

`verification/verus/main.rs` includes the same Rust files. The annotations
live in the source as `#[cfg_attr(verus_keep_ghost, verus_spec(...))]`, so the
normal build ignores them (ADR 0001). Verus turns them into verification
conditions for Z3: postconditions of `classify`, loop invariants and a
`decreases` measure for `sequence`, and implicit overflow checks everywhere.

## 5. Bit-precise model checking: Kani

`verification/kani/src/harnesses.rs`. `kani::any::<u64>()` is *every* `u64`
at once: `classify_correct_for_all_u64` is a complete check, not a sample.
Loops are different: `sequence_correct_up_to_6` only covers `n ≤ 6`
(unwind 8). The mutation experiment shows what that costs: a bug that only
appears at multiples of 15 sails through that harness, while the loop-free
harnesses catch it.

## 6. The process as a state machine: Quint, Apalache, TLC

`spec/quint/fizzbuzz.qnt` separates *classify* from *emit*, adds a *Done*
phase, and keeps the previous output in ghost variables so that "written
lines never change" can be an invariant. `N` is chosen nondeterministically
(ADR 0004), so one run covers all `N ≤ MAX_N`.

- Simulation (`quint run`) samples random behaviors: **testing**.
- Apalache checks every behavior up to k steps symbolically: **bounded**.
- TLC enumerates every reachable state of a finite instance: **exhaustive for
  that instance**, and it checks liveness.

Liveness needs an assumption: without weak fairness a behavior may stutter
forever. The negative control `terminationWithoutFairness` is *expected* to
fail, and `make verify` fails if it ever passes.

None of this is about the Rust code. The model and the code meet in
`tests/model_based` (Quint Connect): traces generated from the model are
replayed on `Generator`, comparing the observable state after each step.

## 7. Verifying the verifiers: mutation testing

`make mutation-test` injects defects (wrong order of checks, off-by-one,
overflow, duplicates, missing lines, reversed order, early stop,
non-termination, rendering and CLI bugs, and one *equivalent* change) and
records which method notices. VERIFICATION_MATRIX.md shows that every method
has blind spots, and why, e.g. Verus and Aeneas never look at `cli.rs`.

## 8. Putting it together

ASSURANCE_CASE.md states the top-level claim and argues for it from the
pieces above, marking each piece as proof, exhaustive check, bounded check,
or test, and lists what remains unguaranteed. The habit to take away: never
let a green check stand for more than it checked.
