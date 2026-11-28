import FizzBuzzSpec
import FizzBuzzExamples
import FizzBuzzRefinement

/-!
# Axiom audit

A successful `lake build` is not yet evidence that a theorem is proved:
Lean accepts `sorry` (an unproved placeholder) with a warning, and accepts
any `axiom` declaration as a new truth. A single `axiom fizzbuzz_ok : False`
would make every statement provable.

`#print axioms t` lists every axiom the proof of `t` depends on, transitively.
`scripts/axiom_audit.sh` runs this file and fails unless each theorem uses
only Lean's three standard axioms, which Mathlib itself relies on:

* `propext` — logically equivalent propositions are equal;
* `Classical.choice` — the axiom of choice (it gives classical logic, e.g.
  case analysis on any proposition);
* `Quot.sound` — equal-up-to-a-relation elements of a quotient are equal.

`sorry` would show up as `sorryAx`, `native_decide` as `Lean.ofReduceBool`;
both make the audit fail. The script also greps the Lean sources for
`sorry`, `admit` and `axiom`. Every main theorem of `spec/lean` and
`verification/aeneas/proofs` is listed below; add new ones here.
-/

open FizzBuzzSpec FizzBuzzRefinement

#print axioms fizz_iff
#print axioms buzz_iff
#print axioms fizzbuzz_iff
#print axioms number_iff
#print axioms classification_exhaustive
#print axioms classification_exclusive
#print axioms classification_deterministic
#print axioms classify_spec
#print axioms classification_periodic
#print axioms classification_minimal_period
#print axioms tag_period_iff
#print axioms output_not_periodic
#print axioms fizz_count
#print axioms buzz_count
#print axioms fizzbuzz_count
#print axioms number_count
#print axioms count_conservation
#print axioms sequence_length
#print axioms sequence_correctness
#print axioms sequence_spec
#print axioms output_zero
#print axioms FizzBuzzSpec.Examples.output_fifteen
#print axioms classify_correct
#print axioms step_correct
#print axioms sequence_correct
#print axioms implementation_correctness
