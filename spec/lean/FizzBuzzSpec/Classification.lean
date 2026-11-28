/-
  FizzBuzz Formal Methods Edition: mathematical specification (R1).

  The classification is an algebraic data type, not a string. Rendering to
  text is a separate responsibility (`FizzBuzzSpec.Render`).

  The definition below is written with the divisibility relation `∣` on the
  mathematical naturals `ℕ`. It deliberately does not mention `15` or `%`;
  the Rust implementation uses `n % 15 == 0`, and the bridge between the two
  is a theorem (`fizzbuzz_iff`, and `FizzBuzzRefinement`), not a definition.
-/
module

public import Mathlib

@[expose] public section

namespace FizzBuzzSpec

/-- The result of classifying one number. -/
inductive Classification where
  | fizz
  | buzz
  | fizzBuzz
  | number (n : ℕ)
  deriving DecidableEq, Repr

/-- The classification with the number forgotten. Periodicity is a property
of tags, not of full results (see `FizzBuzzSpec.Period`). -/
inductive Tag where
  | fizz
  | buzz
  | fizzBuzz
  | number
  deriving DecidableEq, Repr

def Classification.tag : Classification → Tag
  | .fizz => .fizz
  | .buzz => .buzz
  | .fizzBuzz => .fizzBuzz
  | .number _ => .number

@[simp] theorem Classification.tag_fizz : Classification.fizz.tag = .fizz := rfl
@[simp] theorem Classification.tag_buzz : Classification.buzz.tag = .buzz := rfl
@[simp] theorem Classification.tag_fizzBuzz : Classification.fizzBuzz.tag = .fizzBuzz := rfl
@[simp] theorem Classification.tag_number (n : ℕ) : (Classification.number n).tag = .number := rfl

/-- The four mutually exclusive cases of the requirement, as predicates. -/
def IsFizzBuzz (n : ℕ) : Prop := 3 ∣ n ∧ 5 ∣ n
def IsFizz (n : ℕ) : Prop := 3 ∣ n ∧ ¬ 5 ∣ n
def IsBuzz (n : ℕ) : Prop := ¬ 3 ∣ n ∧ 5 ∣ n
def IsNumber (n : ℕ) : Prop := ¬ 3 ∣ n ∧ ¬ 5 ∣ n

/-- The requirement as a relation: `Spec n c` means "`c` is a correct
classification of `n`". Implementations are judged against this relation. -/
def Spec (n : ℕ) : Classification → Prop
  | .fizzBuzz => IsFizzBuzz n
  | .fizz => IsFizz n
  | .buzz => IsBuzz n
  | .number m => m = n ∧ IsNumber n

/-- The specification as a function. It is total on `ℕ`; the requirement only
uses it on `n ≥ 1` (`0` would be `fizzBuzz`, since every number divides `0`). -/
def classify (n : ℕ) : Classification :=
  if 3 ∣ n ∧ 5 ∣ n then .fizzBuzz
  else if 3 ∣ n then .fizz
  else if 5 ∣ n then .buzz
  else .number n

theorem fizz_iff (n : ℕ) : classify n = .fizz ↔ 3 ∣ n ∧ ¬ 5 ∣ n := by
  unfold classify; split_ifs <;> simp_all

theorem buzz_iff (n : ℕ) : classify n = .buzz ↔ ¬ 3 ∣ n ∧ 5 ∣ n := by
  unfold classify; split_ifs <;> simp_all

/-- "Divisible by both 3 and 5" is the same as "divisible by 15". -/
theorem dvd_three_and_five_iff (n : ℕ) : 3 ∣ n ∧ 5 ∣ n ↔ 15 ∣ n := by
  constructor
  · rintro ⟨h3, h5⟩
    exact Nat.Coprime.mul_dvd_of_dvd_of_dvd (by norm_num) h3 h5
  · intro h
    exact ⟨dvd_trans (by norm_num) h, dvd_trans (by norm_num) h⟩

theorem fizzbuzz_iff (n : ℕ) : classify n = .fizzBuzz ↔ 15 ∣ n := by
  rw [← dvd_three_and_five_iff]
  unfold classify; split_ifs <;> simp_all

theorem number_iff (n m : ℕ) : classify n = .number m ↔ m = n ∧ ¬ 3 ∣ n ∧ ¬ 5 ∣ n := by
  unfold classify; split_ifs <;> simp_all [eq_comm]

/-- Every number is in at least one case. -/
theorem classification_exhaustive (n : ℕ) :
    IsFizzBuzz n ∨ IsFizz n ∨ IsBuzz n ∨ IsNumber n := by
  unfold IsFizzBuzz IsFizz IsBuzz IsNumber; tauto

/-- No number is in two cases. -/
theorem classification_exclusive (n : ℕ) :
    ¬ (IsFizzBuzz n ∧ IsFizz n) ∧ ¬ (IsFizzBuzz n ∧ IsBuzz n) ∧
    ¬ (IsFizzBuzz n ∧ IsNumber n) ∧ ¬ (IsFizz n ∧ IsBuzz n) ∧
    ¬ (IsFizz n ∧ IsNumber n) ∧ ¬ (IsBuzz n ∧ IsNumber n) := by
  unfold IsFizzBuzz IsFizz IsBuzz IsNumber; tauto

/-- The relation `Spec` is functional: a number has at most one correct
classification. -/
theorem classification_deterministic (n : ℕ) (c₁ c₂ : Classification)
    (h₁ : Spec n c₁) (h₂ : Spec n c₂) : c₁ = c₂ := by
  cases c₁ <;> cases c₂ <;>
    simp_all [Spec, IsFizzBuzz, IsFizz, IsBuzz, IsNumber]

/-- ... and at least one: the function `classify` satisfies the relation. -/
theorem classify_spec (n : ℕ) : Spec n (classify n) := by
  unfold classify Spec IsFizzBuzz IsFizz IsBuzz IsNumber
  split_ifs <;> simp_all

/-- Hence `Spec n c` holds exactly for `c = classify n`. -/
theorem spec_iff_eq_classify (n : ℕ) (c : Classification) :
    Spec n c ↔ c = classify n :=
  ⟨fun h => classification_deterministic n c _ h (classify_spec n),
   fun h => h ▸ classify_spec n⟩

end FizzBuzzSpec
