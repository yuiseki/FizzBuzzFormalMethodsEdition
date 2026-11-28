/-
  Periodicity (R1). Two different statements, kept apart on purpose:

  * the *tag* of the classification is periodic, with least positive period 15;
  * the *full* classification (which contains the number itself) is not
    periodic at all, for any positive period.
-/
module

public import FizzBuzzSpec.Classification

@[expose] public section

namespace FizzBuzzSpec

/-- `p` is a period of the tag sequence. -/
def IsTagPeriod (p : ℕ) : Prop := ∀ n, (classify (n + p)).tag = (classify n).tag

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

theorem classification_periodic : IsTagPeriod 15 := by
  intro n
  rw [tag_mod (n + 15), tag_mod n, Nat.add_mod_right]

/-- Every tag period is a multiple of 15. -/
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

/-- 15 is the least positive period of the tag sequence. -/
theorem classification_minimal_period :
    IsTagPeriod 15 ∧ ∀ p, 0 < p → IsTagPeriod p → 15 ≤ p := by
  refine ⟨classification_periodic, fun p hp h => ?_⟩
  exact Nat.le_of_dvd hp ((tag_period_iff p).1 h)

/-- The full result is not periodic: it carries the number itself. -/
theorem output_not_periodic (p : ℕ) (hp : 0 < p) : ∃ n, classify (n + p) ≠ classify n := by
  refine ⟨1, fun h => ?_⟩
  have h1 : classify 1 = .number 1 := by decide
  rw [h1, number_iff] at h
  omega

end FizzBuzzSpec
