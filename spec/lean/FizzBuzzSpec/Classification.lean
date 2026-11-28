module

public import Mathlib

/-!
# The mathematical specification of FizzBuzz (SPECIFICATION.md R1)

This file says what a correct classification *is*, without saying how to
compute one efficiently. Every other artifact is judged against it: the Rust
code (through `verification/aeneas/proofs`), and indirectly the Verus
contracts, the Kani and Proptest oracles and the Quint model, which are
independent transcriptions of the same requirement.

## Reading Lean as a programmer: propositions are types

Lean is a typed functional language in which *statements are types* and
*proofs are values of those types*. This is the Curry–Howard correspondence,
and it is visible directly in the code below:

| logic | Lean type | a proof is… |
|---|---|---|
| `A ∧ B` | a pair type | a pair `⟨a, b⟩` of a proof of `A` and a proof of `B` |
| `A → B` | a function type | a function turning a proof of `A` into a proof of `B` |
| `A ↔ B` | a structure of two functions | `⟨A → B, B → A⟩` |
| `∀ n : ℕ, P n` | a dependent function type | a function that, given any `n`, returns a proof of `P n` |
| `False` | a type with no values | (impossible) |

So a `theorem` is a definition whose type is the statement. Read
`classification_deterministic` below as a function signature: given `n`,
two classifications, and evidence `h₁ : Spec n c₁` and `h₂ : Spec n c₂`, it
returns evidence of `c₁ = c₂`. `spec_iff_eq_classify` is written as such a
value outright: a pair (`⟨…, …⟩`) of two functions (`fun h => …`).

Most proofs here use `by` and *tactics* instead. Tactics are commands that
construct the proof term step by step (`unfold` a definition, `split_ifs` to
reason by case, `simp_all` to simplify, `omega` for linear arithmetic). They
are a convenience for writing proofs; what is checked is the term they
produce. The comments below explain each proof's idea, not each tactic.

## What the Lean kernel checks, and what it does not

The *kernel* is a small type checker. When a file builds, the kernel has
checked that every proof term has the type its theorem claims. It does not
check that the theorem says what you meant: that is why each statement below
is paired with the requirement it formalises. It also accepts declared
axioms and `sorry` (an "assume this" placeholder) with only a warning, which
is why `scripts/axiom_audit.sh` lists the axioms every main theorem depends on.

## Design decisions in this file

- **ℕ, not `u64`.** The requirement is about numbers, which do not overflow.
  The specification uses the mathematical naturals `ℕ`; the implementation
  uses 64-bit machine integers. Keeping them apart means the specification
  cannot inherit machine limitations by accident, and the correspondence
  (a `u64` value `x` denotes the natural number `x.val`) becomes an explicit
  part of the refinement proof instead of an assumption.
- **Independent of the implementation.** The rule is stated with the
  divisibility relation `∣` and never mentions `15` or `%`. The Rust code
  tests `n % 15`. The bridge is a theorem, `fizzbuzz_iff`, so the proof that
  the code is correct is not "the same definition twice".
- **An algebraic data type, not a string,** for the reasons given in
  `implementation/rust/src/classify.rs`; text is `FizzBuzzSpec.Render`.
- **Both a relation and a function.** `Spec n c` ("`c` is a correct answer
  for `n`") is the requirement read literally; `classify` is a function that
  computes an answer. `spec_iff_eq_classify` proves they agree, so later
  proofs can use whichever is convenient.

Checked by `lake build FizzBuzzSpec` (part of `make prove`).
-/

@[expose] public section

namespace FizzBuzzSpec

/-- The result of classifying one number (R1.2). The counterpart of the Rust
enum `Classification`, except that `number` carries a natural number. -/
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

/-- Forget the number. -/
def Classification.tag : Classification → Tag
  | .fizz => .fizz
  | .buzz => .buzz
  | .fizzBuzz => .fizzBuzz
  | .number _ => .number

-- One equation per constructor, registered for `simp`. Without them, `simp`
-- would unfold `tag` into a `match` everywhere, including inside the
-- functions passed to `List.countP`, and the counting proofs in
-- `Sequence.lean` would no longer close.
@[simp] theorem Classification.tag_fizz : Classification.fizz.tag = .fizz := rfl
@[simp] theorem Classification.tag_buzz : Classification.buzz.tag = .buzz := rfl
-- One equation per constructor, registered for `simp`. Without them, `simp`
-- would unfold `tag` into a `match` everywhere, including inside the
-- functions passed to `List.countP`, and the counting proofs in
-- `Sequence.lean` would no longer close.
@[simp] theorem Classification.tag_fizzBuzz : Classification.fizzBuzz.tag = .fizzBuzz := rfl
@[simp] theorem Classification.tag_number (n : ℕ) : (Classification.number n).tag = .number := rfl

/-- The four cases of R1.3, as predicates (`Prop`-valued functions: each
`IsFizz n` is a statement that may be true or false, not a boolean that is
computed). -/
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

/-- The specification as a function (R1.1, R1.3). It is total on `ℕ`; the
requirement only uses it on `n ≥ 1` (`0` would be `fizzBuzz`, since every
number divides `0`).

`3 ∣ n` is a proposition, yet it appears in an `if`. That works because
divisibility on `ℕ` is *decidable*: Mathlib provides an algorithm deciding
it, which `if` uses. -/
def classify (n : ℕ) : Classification :=
  if 3 ∣ n ∧ 5 ∣ n then .fizzBuzz
  else if 3 ∣ n then .fizz
  else if 5 ∣ n then .buzz
  else .number n

/-! ## Characterisations of each case (R1.3)

Each `_iff` theorem says exactly when one result occurs. The proofs share one
idea: unfold `classify`, split on each `if`, and in every branch the
hypotheses decide the goal. -/

/-- When the result is `fizz`. -/
theorem fizz_iff (n : ℕ) : classify n = .fizz ↔ 3 ∣ n ∧ ¬ 5 ∣ n := by
  unfold classify; split_ifs <;> simp_all

/-- When the result is `buzz`. -/
theorem buzz_iff (n : ℕ) : classify n = .buzz ↔ ¬ 3 ∣ n ∧ 5 ∣ n := by
  unfold classify; split_ifs <;> simp_all

/-- "Divisible by both 3 and 5" is the same as "divisible by 15".

This is the one piece of number theory in the project, and the reason the
implementation may test `n % 15` while the specification says "3 and 5".
Idea: `→` holds because 3 and 5 are coprime (a common multiple of coprime
numbers is a multiple of their product); `←` because 3 and 5 divide 15 and
divisibility is transitive. Used by `fizzbuzz_iff`, by the counting proofs,
and by the refinement proof of the Rust `classify`. -/
theorem dvd_three_and_five_iff (n : ℕ) : 3 ∣ n ∧ 5 ∣ n ↔ 15 ∣ n := by
  constructor
  · rintro ⟨h3, h5⟩
    exact Nat.Coprime.mul_dvd_of_dvd_of_dvd (by norm_num) h3 h5
  · intro h
    exact ⟨dvd_trans (by norm_num) h, dvd_trans (by norm_num) h⟩

/-- When the result is `fizzBuzz`: exactly the multiples of 15. Stated with
`15 ∣ n` on purpose; it is the statement the implementation's test
corresponds to. -/
theorem fizzbuzz_iff (n : ℕ) : classify n = .fizzBuzz ↔ 15 ∣ n := by
  rw [← dvd_three_and_five_iff]
  unfold classify; split_ifs <;> simp_all

/-- When the result is `number m`: `m` is `n` itself and neither 3 nor 5
divides `n`. The `m = n` part is what rules out an implementation that
prints the wrong number. -/
theorem number_iff (n m : ℕ) : classify n = .number m ↔ m = n ∧ ¬ 3 ∣ n ∧ ¬ 5 ∣ n := by
  unfold classify; split_ifs <;> simp_all [eq_comm]

/-! ## The rule determines exactly one answer (R1.3)

Exhaustive (at least one case applies), exclusive (at most one), hence
deterministic. Without these, "the" classification of `n` would not be well
defined, and `Spec` could allow two answers or none. -/

/-- Every number is in at least one case. A propositional tautology once the
definitions are unfolded (`tauto` finds it). -/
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
classification. Read the signature as a function type: it consumes evidence
`h₁`, `h₂` and produces evidence of `c₁ = c₂`. Proof: try all 4 × 4 pairs of
cases; mismatched pairs have contradictory hypotheses. -/
theorem classification_deterministic (n : ℕ) (c₁ c₂ : Classification)
    (h₁ : Spec n c₁) (h₂ : Spec n c₂) : c₁ = c₂ := by
  cases c₁ <;> cases c₂ <;>
    simp_all [Spec, IsFizzBuzz, IsFizz, IsBuzz, IsNumber]

/-- ... and at least one: the function `classify` satisfies the relation.
This is the fact the end-to-end theorem `implementation_correctness`
(`verification/aeneas/proofs`) uses to conclude `Spec n (abs c)` for the
value `c` returned by the Rust code. -/
theorem classify_spec (n : ℕ) : Spec n (classify n) := by
  unfold classify Spec IsFizzBuzz IsFizz IsBuzz IsNumber
  split_ifs <;> simp_all

/-- Hence `Spec n c` holds exactly for `c = classify n`.

Written without tactics, as a term: `⟨forward, backward⟩` where `forward`
is a function from a proof of `Spec n c` to a proof of `c = classify n`
(apply determinism to `h` and `classify_spec n`), and `backward` rewrites
with the equation `h` (`▸`). This is Curry–Howard in its plainest form. -/
theorem spec_iff_eq_classify (n : ℕ) (c : Classification) :
    Spec n c ↔ c = classify n :=
  ⟨fun h => classification_deterministic n c _ h (classify_spec n),
   fun h => h ▸ classify_spec n⟩

end FizzBuzzSpec
