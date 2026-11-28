module

public import FizzBuzzSpec.Classification

/-!
# Periodicity (SPECIFICATION.md R1.4)

Two different statements, kept apart on purpose:

* the *tag* (`fizz`/`buzz`/`fizzBuzz`/`number`) repeats with period 15, and 15
  is the least positive period; in fact the periods are exactly the
  multiples of 15;
* the *full* classification (which carries the number itself) is not
  periodic for any positive period.

"FizzBuzz repeats every 15" is true of the first and false of the second, and
a specification or test that conflates them is wrong in a way no type
checker notices. These theorems are not used by the refinement proof; they
are consequences of the specification that any correct reading of R1 must
have, which makes them a check on the specification itself. Proptest checks
the same facts on the Rust code by sampling (`tag_period_15`,
`no_smaller_tag_period`).

The key idea: the tag of `n` depends only on `n % 15` (`tag_mod`), because 3
and 5 divide 15. Minimality then needs a single witness: `n = 0` has tag
`fizzBuzz`, and the only numbers with that tag are multiples of 15.
-/

@[expose] public section

namespace FizzBuzzSpec

/-- `p` is a period of the tag sequence: shifting by `p` never changes a tag. -/
def IsTagPeriod (p : ℕ) : Prop := ∀ n, (classify (n + p)).tag = (classify n).tag

/-- The `fizzBuzz` tag marks exactly the multiples of 15 (from `fizzbuzz_iff`). -/
theorem tag_eq_fizzBuzz_iff (n : ℕ) : (classify n).tag = .fizzBuzz ↔ 15 ∣ n := by
  rw [← fizzbuzz_iff]
  cases h : classify n <;> simp [Classification.tag]

/-- The tag of `n` depends only on `n % 15`. -/
theorem tag_mod (n : ℕ) : (classify n).tag = (classify (n % 15)).tag := by
  have h3 : 3 ∣ n ↔ 3 ∣ n % 15 :=
    (Nat.dvd_mod_iff (by norm_num : 3 ∣ 15)).symm
  have h5 : 5 ∣ n ↔ 5 ∣ n % 15 :=
    (Nat.dvd_mod_iff (by norm_num : 5 ∣ 15)).symm
  unfold classify
  simp only [h3, h5]
  split_ifs <;> rfl

/-- 15 is a period: `n + 15` and `n` have the same remainder mod 15. -/
theorem classification_periodic : IsTagPeriod 15 := by
  intro n
  rw [tag_mod (n + 15), tag_mod n, Nat.add_mod_right]

/-- The periods are exactly the multiples of 15. `→`: a period `p` maps the
tag of `0` (`fizzBuzz`) to the tag of `p`, so `15 ∣ p`. `←`: induction on the
multiple, using `classification_periodic` at each step. -/
theorem tag_period_iff (p : ℕ) : IsTagPeriod p ↔ 15 ∣ p := by
  constructor
  · intro h
    have := h 0
    rw [Nat.zero_add] at this
    rw [← tag_eq_fizzBuzz_iff, this]
    rfl
  · rintro ⟨k, rfl⟩ n
    induction k with
    | zero => rfl
    | succ k ih =>
      rw [show n + 15 * (k + 1) = (n + 15 * k) + 15 by ring, classification_periodic, ih]

/-- 15 is the least positive period of the tag sequence (a positive multiple of
15 is at least 15). The universally quantified `∀ p` is what a test cannot
check: Proptest samples `p < 15`, this covers every `p`. -/
theorem classification_minimal_period :
    IsTagPeriod 15 ∧ ∀ p, 0 < p → IsTagPeriod p → 15 ≤ p := by
  refine ⟨classification_periodic, fun p hp h => ?_⟩
  exact Nat.le_of_dvd hp ((tag_period_iff p).1 h)

/-- The full result is not periodic: it carries the number itself. Witness
`n = 1`: `classify 1 = number 1`, and `classify (1 + p)` is either a word or
`number (1 + p)`, never `number 1`. -/
theorem output_not_periodic (p : ℕ) (hp : 0 < p) : ∃ n, classify (n + p) ≠ classify n := by
  refine ⟨1, fun h => ?_⟩
  have h1 : classify 1 = .number 1 := by decide
  rw [h1, number_iff] at h
  omega

end FizzBuzzSpec
