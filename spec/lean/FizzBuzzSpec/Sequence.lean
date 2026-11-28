module

public import FizzBuzzSpec.Classification

/-!
# The output sequence and its counts (SPECIFICATION.md R3)

`fizzbuzzSeq N` is the specification of the whole output: a list, not a
loop. "Process 1..N in order, none skipped, none repeated" is not stated as
a list of separate properties here; it is built into the definition (the
`i`-th element is the classification of `i + 1`), and the theorems read it
back. The Rust `sequence` and `Generator` are proved to produce exactly this
list in `verification/aeneas/proofs` (`sequence_correct`), and the Quint
model's invariants (`noDuplicates`, `ascendingOrder`, `completeOnDone`, …)
are the same requirement seen as a process.

The counting theorems (R3.4) are consequences, not requirements of the
code: like periodicity, they check that the specification means what we
think. The strategy is the same for all of them: count over `Finset.range N`
instead of the list (`countP_seq`), use Mathlib's
`Nat.card_multiples : #{e ∈ range n | p ∣ e + 1} = n / p` for "how many
multiples of `p` in `1..N`", split each set by a second predicate, and let
`omega` (a decision procedure for linear arithmetic over ℕ and ℤ, including
division by constants) finish. Proptest checks the same formulas on the Rust
output by sampling (`counts_match_proved_formulas`).
-/

@[expose] public section

namespace FizzBuzzSpec

open Finset

/-- The classifications of `1, 2, …, N`, in this order (R3.1, R3.2). For
`N = 0` it is the empty list (R3.3). -/
def fizzbuzzSeq (N : ℕ) : List Classification :=
  (List.range N).map (fun i => classify (i + 1))

/-- Exactly `N` elements (R3.1); used to prove the loop invariant of the Rust
`sequence` (the vector's length equals the generator's counter). -/
theorem sequence_length (N : ℕ) : (fizzbuzzSeq N).length = N := by
  simp [fizzbuzzSeq]

/-- The element at (0-based) position `i` is the classification of `i + 1`
(R3.2). The hypothesis `h` is part of the statement because indexing a list
out of bounds is not even well-typed: `(fizzbuzzSeq N)[i]` needs a proof
that `i` is in range. -/
theorem sequence_correctness (N i : ℕ) (h : i < (fizzbuzzSeq N).length) :
    (fizzbuzzSeq N)[i] = classify (i + 1) := by
  simp [fizzbuzzSeq]

/-- Equivalently, through the relation: position `i` holds a correct
classification of `i + 1`, and nothing else. -/
theorem sequence_spec (N i : ℕ) (h : i < (fizzbuzzSeq N).length) :
    Spec (i + 1) (fizzbuzzSeq N)[i] := by
  rw [sequence_correctness]; exact classify_spec _

/-- Counting over the output sequence = counting over `Finset.range`, which
is where Mathlib's counting lemmas live. Induction on `N`, appending one
element at a time. -/
theorem countP_seq (N : ℕ) (q : Classification → Bool) :
    (fizzbuzzSeq N).countP q = #{e ∈ range N | q (classify (e + 1))} := by
  rw [fizzbuzzSeq, List.countP_map, card_filter, sum_range]
  induction N with
  | zero => simp
  | succ N ih =>
    rw [List.range_succ, List.countP_append, ih, Fin.sum_univ_castSucc]
    simp [List.countP_cons]

/-- How many `k ∈ 1..N` (written `k = e + 1`, `e ∈ range N`) are multiples of `p`. -/
private theorem card_dvd (N p : ℕ) : #{e ∈ range N | p ∣ e + 1} = N / p :=
  Nat.card_multiples N p

/-- Splitting a count by a second predicate `Q`: `#P = #(P ∧ Q) + #(P ∧ ¬Q)`. -/
private theorem split_card (s : Finset ℕ) (P Q : ℕ → Prop) [DecidablePred P]
    [DecidablePred Q] : #{e ∈ s | P e} = #{e ∈ s | P e ∧ Q e} + #{e ∈ s | P e ∧ ¬ Q e} := by
  rw [← filter_filter, ← filter_filter, card_filter_add_card_filter_not]

/-- How many elements of the output are `fizz` (similarly below). -/
def fizzCount (N : ℕ) : ℕ := (fizzbuzzSeq N).countP (· == .fizz)
def buzzCount (N : ℕ) : ℕ := (fizzbuzzSeq N).countP (· == .buzz)
def fizzbuzzCount (N : ℕ) : ℕ := (fizzbuzzSeq N).countP (· == .fizzBuzz)
def numberCount (N : ℕ) : ℕ := (fizzbuzzSeq N).countP (fun c => c.tag == .number)

/-- `⌊N/15⌋` FizzBuzz: the multiples of 15 in `1..N`. -/
theorem fizzbuzz_count (N : ℕ) : fizzbuzzCount N = N / 15 := by
  rw [fizzbuzzCount, countP_seq, ← card_dvd]
  congr 1; ext e; simp [fizzbuzz_iff]

/-- The multiples of 3 are the `fizz`es plus the `fizzBuzz`es. -/
private theorem card_by3 (N : ℕ) :
    N / 3 = fizzCount N + fizzbuzzCount N := by
  rw [← card_dvd, split_card _ _ (fun e => 5 ∣ e + 1), fizzCount, fizzbuzzCount, countP_seq, countP_seq,
    Nat.add_comm]
  congr 2 <;> ext e <;> simp [fizz_iff, ← dvd_three_and_five_iff, fizzbuzz_iff]

/-- The multiples of 5 are the `buzz`es plus the `fizzBuzz`es. -/
private theorem card_by5 (N : ℕ) :
    N / 5 = buzzCount N + fizzbuzzCount N := by
  rw [← card_dvd, split_card _ _ (fun e => 3 ∣ e + 1), buzzCount, fizzbuzzCount, countP_seq, countP_seq,
    Nat.add_comm]
  congr 2 <;> ext e <;> simp [buzz_iff, ← dvd_three_and_five_iff, fizzbuzz_iff, and_comm]

/-- `⌊N/3⌋ − ⌊N/15⌋` Fizz. -/
theorem fizz_count (N : ℕ) : fizzCount N = N / 3 - N / 15 := by
  have := card_by3 N; have := fizzbuzz_count N; omega

/-- `⌊N/5⌋ − ⌊N/15⌋` Buzz. -/
theorem buzz_count (N : ℕ) : buzzCount N = N / 5 - N / 15 := by
  have := card_by5 N; have := fizzbuzz_count N; omega

/-- Every element is counted exactly once: the four counts sum to `N`. This
is exhaustiveness and exclusiveness again, now for the whole output. Proof
by induction on the list: each element adds 1 to exactly one count. -/
theorem count_conservation (N : ℕ) :
    fizzCount N + buzzCount N + fizzbuzzCount N + numberCount N = N := by
  unfold fizzCount buzzCount fizzbuzzCount numberCount
  conv => rhs; rw [← sequence_length N]
  induction (fizzbuzzSeq N) with
  | nil => rfl
  | cons c l ih =>
    simp only [List.countP_cons, List.length_cons]
    cases c <;> simp <;> omega

/-- `N − ⌊N/3⌋ − ⌊N/5⌋ + ⌊N/15⌋` numbers (inclusion–exclusion), derived from
the other three counts and conservation. -/
theorem number_count (N : ℕ) : numberCount N = N - N / 3 - N / 5 + N / 15 := by
  have := count_conservation N
  have := fizz_count N; have := buzz_count N; have := fizzbuzz_count N
  omega

end FizzBuzzSpec
