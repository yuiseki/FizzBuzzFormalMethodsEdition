---
name: lean-proofs
description: Add or change Lean 4 theorems in spec/lean or verification/aeneas/proofs, build them, and audit their axioms. Use when a requirement changes, a theorem is added, or a Lean build fails.
---

# Lean proofs

## Where things go

- New mathematical facts about FizzBuzz: `spec/lean/FizzBuzzSpec/*.lean`
  (module files: `module`, `public import`, `@[expose] public section`).
- Statements about concrete strings that need `rfl`: `spec/lean/FizzBuzzExamples.lean`
  (non-module; see docs/adr/0006).
- Facts about the Rust implementation: `verification/aeneas/proofs/FizzBuzzRefinement/`.
  State them against `FizzBuzzSpec`, never against another copy of the implementation.

## Procedure

1. Write the statement first and check it says what SPECIFICATION.md says.
   A statement that mentions `% 15` where the requirement says "divisible by
   3 and 5" is a different statement; prove the bridge (`fizzbuzz_iff`).
2. Build only what you touched while iterating:
   `lake build FizzBuzzSpec` / `lake build FizzBuzzRefinement`.
3. Add every new main theorem to `scripts/lean/AxiomAudit.lean`.
4. Run `scripts/lean_build.sh` and `scripts/axiom_audit.sh`.

Success: `Build completed successfully` with no `sorry` warning, and
`PASS: N theorems use only propext, Classical.choice, Quot.sound`.

## Tactics that worked here (Lean v4.36.0, Mathlib v4.36.0)

- Case analysis on `if` chains: `unfold classify; split_ifs <;> simp_all`.
- Counting: `Nat.card_multiples n p : #{e ∈ range n | p ∣ e + 1} = n / p`,
  `Finset.card_filter_add_card_filter_not`; finish with `omega` (it handles
  division by numerals).
- `simp [Classification.tag]` unfolds `tag` inside lambdas of hypotheses and
  breaks `omega`; use the per-constructor `@[simp]` lemmas `tag_fizz` etc.
- Aeneas goals: `step as ⟨x, hx⟩` for `%`/`+`/`push`; `scalar_tac` turns
  `U64` (in)equalities into facts about `.val`; `simp only [bind_ok]` for
  `let g ← ok x`; `spec_iff_ok` turns `m ⦃ x => P x ⦄` into `∃ x, m = ok x ∧ P x`.
- Recursive generated functions (`partial_fixpoint`): prove by induction on
  the number of remaining iterations, not with `termination_by` on the theorem.

## Do not

- `native_decide` (adds `Lean.ofReduceBool`), `sorry`, `admit`, new `axiom`s.
- Edit `verification/aeneas/lean/Fizzbuzz.lean` (regenerate it instead; see
  `skills/rust-verification`).
