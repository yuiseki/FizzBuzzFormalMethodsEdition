# ADR 0002: The Aeneas output is committed and checked for drift

Status: accepted (2026-11-28)

## Decision

- Charon/Aeneas output `verification/aeneas/lean/Fizzbuzz.lean` is committed,
  so that `lake build` checks every proof without the Aeneas binary.
- `scripts/aeneas_extract.sh --check` regenerates it from the current Rust
  code and fails if the committed file differs. It is part of `make prove`.
- Aeneas runs with `-loops-to-rec`: the `while let` loop of `sequence`
  becomes a recursive Lean function (`partial_fixpoint`), which is proved by
  induction on the number of remaining iterations. Without the flag Aeneas
  emits a `loop` combinator; both are Aeneas outputs, the recursive form was
  simpler to reason about.
- The intermediate LLBC file is not committed.

## Consequences

Any change to `classify.rs` or `sequence.rs` that changes the generated Lean,
even a moved line (source spans are in comments), requires regenerating the
file and re-checking the proofs.
