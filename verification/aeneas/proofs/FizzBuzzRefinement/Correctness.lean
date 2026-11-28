import Fizzbuzz
import FizzBuzzSpec

/-!
# The Rust implementation meets the specification

This file is where the two independent halves of the project meet:

* `Fizzbuzz` — the Lean functions that Aeneas generated from the Rust code
  (`fizzbuzz.classify.classify`, `…Generator.step`, `…sequence`), over
  machine integers `U64`, returning `Result`. How the translation works and
  why it must be trusted: `verification/aeneas/README.md`.
* `FizzBuzzSpec` — the specification over `ℕ` (`spec/lean`).

## The shape of every statement

`m ⦃ x => P x ⦄` is Aeneas' Hoare-style triple with **total correctness**:
`m` terminates, does not fail (no panic, no overflow, no vector-size
failure), and its result satisfies `P`. Compare Verus' `ensures` in
`implementation/rust/src/sequence.rs`: same idea, different machinery (here
a theorem in Lean's logic, there formulas discharged by an SMT solver).

The bridge between the two worlds is the *abstraction function* `abs`, which
maps implementation values to specification values (`Number (n : U64)` ↦
`number n.val`). The main theorems say: whatever the code returns, its
abstraction is what the specification demands. That is a *refinement*
proof: the implementation refines the specification.

## The chain of proofs

1. `classify_correct` — the code tests `% 15`, `% 3`, `% 5` in sequence;
   each `%` is a step that cannot fail (the divisor is a nonzero constant).
   In each branch the remainder fact (`n.val % 15 = 0` etc.) is turned into
   divisibility and matched to the specification by `fizzbuzz_iff`,
   `fizz_iff`, `buzz_iff` or `number_iff`.
2. `step_correct` — one generator step, from any state satisfying the
   invariant `current ≤ limit`. The `+ 1` cannot overflow because
   `current < limit ≤ U64.max` in the branch where it happens.
3. `sequence_loop_correct` — the loop (translated into a recursive function)
   keeps the invariant "`v` abstracts to the specification's sequence for
   `1..current`". Proved by induction on the number of remaining iterations
   `limit - current`, which also proves termination.
4. `implementation_correctness` — the two results in plain form
   (`= ok c`, via `spec_iff_ok`).

The tactic `step` (from Aeneas) advances through one monadic operation of the
generated code using that operation's specification lemma; `scalar_tac`
turns facts about `U64` values into arithmetic on their `.val`.

## What these theorems do not say

They are about the generated Lean functions. That those behave like the
compiled Rust code is trusted (TRUSTED_COMPUTING_BASE.md). `render`, `cli`
and `main` are not translated, so nothing here covers the printed text.

Checked by `lake build FizzBuzzRefinement`; the generated file is kept in
sync with the Rust code by `scripts/aeneas_extract.sh --check`.
-/

open Aeneas Aeneas.Std Aeneas.Std.WP Result

namespace FizzBuzzRefinement

open fizzbuzz

/-- A total-correctness triple is the same as "returns `ok x` with `P x`".
`Result` has three kinds of outcome (`ok`, a failure, and divergence); the
triple is false for the last two, so it amounts to `m = ok x`. Used to state
`implementation_correctness` without the triple notation. -/
theorem spec_iff_ok {α} (m : Result α) (P : α → Prop) :
    spec m P ↔ ∃ x, m = ok x ∧ P x := by
  constructor
  · intro h
    cases m with
    | ret r => exact ⟨r, rfl, (spec_ok r).1 h⟩
    | vis i k => exact ((spec_vis i k).1 h).elim
    | div => exact (spec_div.1 h).elim
  · rintro ⟨x, rfl, hx⟩
    exact (spec_ok x).2 hx

/-- Abstraction function from implementation values to specification values.
`Number` carries a 64-bit machine integer; its value is a natural number. -/
def abs : classify.Classification → FizzBuzzSpec.Classification
  | .Fizz => .fizz
  | .Buzz => .buzz
  | .FizzBuzz => .fizzBuzz
  | .Number n => .number n.val

/-- `classify` never panics and agrees with the specification on every `u64`
(R1, R5.3). Note the quantifier: one proof covers all 2^64 inputs, compared
with Kani, which checks the same claim by symbolic search, and Proptest,
which samples it. -/
theorem classify_correct (n : U64) :
    classify.classify n ⦃ c => abs c = FizzBuzzSpec.classify n.val ⦄ := by
  unfold classify.classify
  step as ⟨i, hi⟩
  split
  · rename_i h
    have h15 : 15 ∣ n.val := by
      have : i.val = 0 := by simp [h]
      omega
    simp [abs, (FizzBuzzSpec.fizzbuzz_iff _).2 h15]
  · rename_i h
    have h15 : ¬ 15 ∣ n.val := by
      intro hd
      apply h
      have : i.val = 0 := by omega
      scalar_tac
    step as ⟨i1, hi1⟩
    split
    · rename_i h'
      have h3 : 3 ∣ n.val := by
        have : i1.val = 0 := by simp [h']
        omega
      have h5 : ¬ 5 ∣ n.val := fun h5 =>
        h15 ((FizzBuzzSpec.dvd_three_and_five_iff _).1 ⟨h3, h5⟩)
      simp [abs, (FizzBuzzSpec.fizz_iff _).2 ⟨h3, h5⟩]
    · rename_i h'
      have h3 : ¬ 3 ∣ n.val := by
        intro hd; apply h'
        have : i1.val = 0 := by omega
        scalar_tac
      step as ⟨i2, hi2⟩
      split
      · rename_i h''
        have h5 : 5 ∣ n.val := by
          have : i2.val = 0 := by simp [h'']
          omega
        simp [abs, (FizzBuzzSpec.buzz_iff _).2 ⟨h3, h5⟩]
      · rename_i h''
        have h5 : ¬ 5 ∣ n.val := by
          intro hd; apply h''
          have : i2.val = 0 := by omega
          scalar_tac
        simp [abs, (FizzBuzzSpec.number_iff _ _).2 ⟨rfl, h3, h5⟩]

/-- One step of the generator, from every state that satisfies the invariant
(the Quint model's `classify` action, at the level of the code). The four
conjuncts mirror the Verus contract of `step`: limit unchanged, invariant
kept, advance-by-one with the right classification, or no change once done. -/
theorem step_correct (g : sequence.Generator) (h : g.current.val ≤ g.limit.val) :
    sequence.Generator.step g ⦃ o g' =>
      g'.limit = g.limit ∧ g'.current.val ≤ g'.limit.val ∧
      (g.current.val < g.limit.val →
        g'.current.val = g.current.val + 1 ∧
        o.map abs = some (FizzBuzzSpec.classify g'.current.val)) ∧
      (g.current.val = g.limit.val → g' = g ∧ o = none) ⦄ := by
  unfold sequence.Generator.step
  split
  · rename_i hlt
    step as ⟨i, hi⟩
    step with classify_correct as ⟨c, hc⟩
    have hlt' : g.current.val < g.limit.val := by scalar_tac
    refine ⟨by omega, fun _ => ⟨hi, by simp [hc]⟩, fun heq => ?_⟩
    omega
  · rename_i hge
    have hge' : ¬ g.current.val < g.limit.val := by scalar_tac
    simp [hge', h]

theorem fizzbuzzSeq_succ (k : ℕ) :
    FizzBuzzSpec.fizzbuzzSeq (k + 1) =
      FizzBuzzSpec.fizzbuzzSeq k ++ [FizzBuzzSpec.classify (k + 1)] := by
  simp [FizzBuzzSpec.fizzbuzzSeq, List.range_succ]

/-- Loop invariant: `v` holds the classifications of `1..current`.

Aeneas translated the `while let` loop into the recursive function
`sequence_loop` (defined with `partial_fixpoint`, which Lean accepts without
a termination proof). Termination is therefore part of what is proved here:
by induction on `k = limit - current`. Base case `k = 0`: `step` returns
`none` and the loop returns `v`, which is already the full sequence. Step
case: `step` returns `some c` with the right classification, `push` cannot
fail (the length `current` is below `limit ≤ Usize.max`), and the induction
hypothesis applies to the new state, which has `k - 1` iterations left. -/
theorem sequence_loop_correct_aux (k : ℕ) : ∀ (g : sequence.Generator)
    (v : alloc.vec.Vec classify.Classification),
    g.limit.val - g.current.val = k →
    g.current.val ≤ g.limit.val →
    v.val.map abs = FizzBuzzSpec.fizzbuzzSeq g.current.val →
    g.limit.val ≤ Usize.max →
    sequence.sequence_loop g v ⦃ v' =>
      v'.val.map abs = FizzBuzzSpec.fizzbuzzSeq g.limit.val ⦄ := by
  induction k with
  | zero =>
    intro g v hk hg hv hcap
    have heq' : g.current.val = g.limit.val := by omega
    unfold sequence.sequence_loop
    step with step_correct g hg as ⟨o, g1, hlim, hle, hlt, heq⟩
    obtain ⟨rfl, rfl⟩ := heq heq'
    simp [hv, heq']
  | succ k ih =>
    intro g v hk hg hv hcap
    have hlt' : g.current.val < g.limit.val := by omega
    have hlen : v.val.length = g.current.val := by
      have := congrArg List.length hv
      simpa [FizzBuzzSpec.sequence_length] using this
    unfold sequence.sequence_loop
    step with step_correct g hg as ⟨o, g1, hlim, hle, hlt, heq⟩
    obtain ⟨hcur, ho⟩ := hlt hlt'
    cases o with
    | none => simp at ho
    | some c =>
      simp only [Option.map_some, Option.some.injEq] at ho
      simp only
      step as ⟨v1, hv1⟩
      have hv1' : v1.val.map abs = FizzBuzzSpec.fizzbuzzSeq g1.current.val := by
        rw [hv1, List.map_append, hv, List.map_singleton, ho, hcur, fizzbuzzSeq_succ]
      have := ih g1 v1 (by rw [hlim]; omega) hle hv1' (by rw [hlim]; exact hcap)
      rw [hlim] at this
      exact this

theorem sequence_loop_correct (g : sequence.Generator)
    (v : alloc.vec.Vec classify.Classification)
    (hg : g.current.val ≤ g.limit.val)
    (hv : v.val.map abs = FizzBuzzSpec.fizzbuzzSeq g.current.val)
    (hcap : g.limit.val ≤ Usize.max) :
    sequence.sequence_loop g v ⦃ v' =>
      v'.val.map abs = FizzBuzzSpec.fizzbuzzSeq g.limit.val ⦄ :=
  sequence_loop_correct_aux _ g v rfl hg hv hcap

/-- The output sequence is the specification's sequence (R3), for every `n`
whose length fits the vector capacity. The hypothesis `n ≤ Usize.max` comes
from Aeneas' model of `Vec::push`, which fails beyond that size; it is a
real condition of the code, not a convenience. The CLI does not build this
vector (it streams `step`), so the hypothesis does not limit the CLI. -/
theorem sequence_correct (n : U64) (hcap : n.val ≤ Usize.max) :
    sequence.sequence n ⦃ v => v.val.map abs = FizzBuzzSpec.fizzbuzzSeq n.val ⦄ := by
  unfold sequence.sequence sequence.Generator.new
  simp only [bind_ok]
  exact sequence_loop_correct _ _ (by simp) (by simp [FizzBuzzSpec.fizzbuzzSeq]) hcap

/-- **implementation_correctness**: the Rust implementation (as translated by
Aeneas) is correct with respect to the independent specification.
* `classify` returns, without failure, the specified classification of every `u64`;
* `sequence n` returns, without failure, the specified sequence for `1..n`. -/
theorem implementation_correctness :
    (∀ n : U64, ∃ c, classify.classify n = ok c ∧
        FizzBuzzSpec.Spec n.val (abs c)) ∧
    (∀ n : U64, n.val ≤ Usize.max → ∃ v, sequence.sequence n = ok v ∧
        v.val.map abs = FizzBuzzSpec.fizzbuzzSeq n.val) := by
  refine ⟨fun n => ?_, fun n hcap => (spec_iff_ok _ _).1 (sequence_correct n hcap)⟩
  obtain ⟨c, hc, habs⟩ := (spec_iff_ok _ _).1 (classify_correct n)
  exact ⟨c, hc, by rw [habs]; exact FizzBuzzSpec.classify_spec _⟩

end FizzBuzzRefinement
