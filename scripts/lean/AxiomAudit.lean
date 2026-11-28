/- Axiom audit: `scripts/axiom_audit.sh` runs this file and fails unless every
   theorem below depends only on `propext`, `Classical.choice`, `Quot.sound`. -/
import FizzBuzzSpec
import FizzBuzzExamples
import FizzBuzzRefinement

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
