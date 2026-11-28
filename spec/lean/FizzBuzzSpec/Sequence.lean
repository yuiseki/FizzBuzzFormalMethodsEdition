/-
  The output sequence for `1..N` (R3) and the counting theorems.
-/
module

public import FizzBuzzSpec.Classification

@[expose] public section

namespace FizzBuzzSpec

open Finset

/-- The classifications of `1, 2, …, N`, in this order. -/
def fizzbuzzSeq (N : ℕ) : List Classification :=
  (List.range N).map (fun i => classify (i + 1))

theorem sequence_length (N : ℕ) : (fizzbuzzSeq N).length = N := by
  simp [fizzbuzzSeq]

/-- The element at (0-based) position `i` is the classification of `i + 1`. -/
theorem sequence_correctness (N i : ℕ) (h : i < (fizzbuzzSeq N).length) :
    (fizzbuzzSeq N)[i] = classify (i + 1) := by
  simp [fizzbuzzSeq]

/-- Equivalently, through the relation: position `i` holds a correct
classification of `i + 1`, and nothing else. -/
theorem sequence_spec (N i : ℕ) (h : i < (fizzbuzzSeq N).length) :
    Spec (i + 1) (fizzbuzzSeq N)[i] := by
  rw [sequence_correctness]; exact classify_spec _

/-- Counting over the output sequence = counting over `Finset.range`. -/
theorem countP_seq (N : ℕ) (q : Classification → Bool) :
    (fizzbuzzSeq N).countP q = #{e ∈ range N | q (classify (e + 1))} := by
  rw [fizzbuzzSeq, List.countP_map, card_filter, sum_range]
  induction N with
  | zero => simp
  | succ N ih =>
    rw [List.range_succ, List.countP_append, ih, Fin.sum_univ_castSucc]
    simp [List.countP_cons]

/-- How many `k ∈ 1..N` (`k = e + 1`) satisfy a decidable predicate. -/
private theorem card_dvd (N p : ℕ) : #{e ∈ range N | p ∣ e + 1} = N / p :=
  Nat.card_multiples N p

private theorem split_card (s : Finset ℕ) (P Q : ℕ → Prop) [DecidablePred P]
    [DecidablePred Q] : #{e ∈ s | P e} = #{e ∈ s | P e ∧ Q e} + #{e ∈ s | P e ∧ ¬ Q e} := by
  rw [← filter_filter, ← filter_filter, card_filter_add_card_filter_not]

def fizzCount (N : ℕ) : ℕ := (fizzbuzzSeq N).countP (· == .fizz)
def buzzCount (N : ℕ) : ℕ := (fizzbuzzSeq N).countP (· == .buzz)
def fizzbuzzCount (N : ℕ) : ℕ := (fizzbuzzSeq N).countP (· == .fizzBuzz)
def numberCount (N : ℕ) : ℕ := (fizzbuzzSeq N).countP (fun c => c.tag == .number)

theorem fizzbuzz_count (N : ℕ) : fizzbuzzCount N = N / 15 := by
  rw [fizzbuzzCount, countP_seq, ← card_dvd]
  congr 1; ext e; simp [fizzbuzz_iff]

private theorem card_by3 (N : ℕ) :
    N / 3 = fizzCount N + fizzbuzzCount N := by
  rw [← card_dvd, split_card _ _ (fun e => 5 ∣ e + 1), fizzCount, fizzbuzzCount, countP_seq, countP_seq,
    Nat.add_comm]
  congr 2 <;> ext e <;> simp [fizz_iff, ← dvd_three_and_five_iff, fizzbuzz_iff]

private theorem card_by5 (N : ℕ) :
    N / 5 = buzzCount N + fizzbuzzCount N := by
  rw [← card_dvd, split_card _ _ (fun e => 3 ∣ e + 1), buzzCount, fizzbuzzCount, countP_seq, countP_seq,
    Nat.add_comm]
  congr 2 <;> ext e <;> simp [buzz_iff, ← dvd_three_and_five_iff, fizzbuzz_iff, and_comm]

theorem fizz_count (N : ℕ) : fizzCount N = N / 3 - N / 15 := by
  have := card_by3 N; have := fizzbuzz_count N; omega

theorem buzz_count (N : ℕ) : buzzCount N = N / 5 - N / 15 := by
  have := card_by5 N; have := fizzbuzz_count N; omega

/-- Every element is counted exactly once. -/
theorem count_conservation (N : ℕ) :
    fizzCount N + buzzCount N + fizzbuzzCount N + numberCount N = N := by
  unfold fizzCount buzzCount fizzbuzzCount numberCount
  conv => rhs; rw [← sequence_length N]
  induction (fizzbuzzSeq N) with
  | nil => rfl
  | cons c l ih =>
    simp only [List.countP_cons, List.length_cons]
    cases c <;> simp <;> omega

theorem number_count (N : ℕ) : numberCount N = N - N / 3 - N / 5 + N / 15 := by
  have := count_conservation N
  have := fizz_count N; have := buzz_count N; have := fizzbuzz_count N
  omega

end FizzBuzzSpec
