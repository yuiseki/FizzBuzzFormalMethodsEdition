//! The ordered sequence for `1..=N` (SPECIFICATION.md R3, R5).
//!
//! # Why a state machine for a `for` loop
//!
//! `for n in 1..=N { ... }` would do, but it would hide the thing we want to
//! reason about: *progress through 1..N*. [`Generator`] makes that progress an
//! explicit, observable state (`current`, `limit`) with one transition
//! ([`Generator::step`]). That state is exactly the state of the Quint model
//! (`spec/quint/fizzbuzz.qnt`), which is what lets the model-based test
//! replay model traces on this code step by step, and it lets the CLI stream
//! output without building a vector (R5.4).
//!
//! # The invariant, and why FizzBuzz has an overflow problem
//!
//! `step` increments `current`. On `u64`, `current + 1` overflows when
//! `current == u64::MAX`, which in debug builds panics and in release builds
//! wraps to 0, restarting the output: an infinite FizzBuzz. The increment is
//! safe only because it happens when `current < limit`, and `limit` is at
//! most `u64::MAX`. Everything therefore rests on the **invariant**
//! `current <= limit`: a property that `new` establishes and `step`
//! preserves, so it holds in every reachable state. The verifiers check this
//! for every possible state, not just those a test happens to reach; mutants
//! M04 and M09 break the bound and are caught by them
//! (see `tests/mutation/README.md`).
//!
//! # Reading the Verus annotations
//!
//! The `verus_spec` attributes (present only when Verus compiles this file,
//! see `classify.rs`) form a contract, checked by *deductive verification*:
//! Verus turns code plus contract into logical formulas, *verification
//! conditions*, and asks the SMT solver Z3 to prove them for all inputs.
//! An SMT (satisfiability modulo theories) solver decides formulas over
//! integers, arrays, etc.; Verus asks it whether a counterexample to a
//! verification condition can exist, and "no" means the condition holds.
//!
//! - `requires P`: a *precondition*, the caller's obligation.
//! - `ensures Q`: a *postcondition*, the function's promise when it returns.
//!   Together they are a Hoare triple `{P} f {Q}` (C. A. R. Hoare, *An Axiomatic
//!   Basis for Computer Programming*, CACM 1969): if `P` holds before the
//!   call, `Q` holds after it. `old(self)` is the state before the call,
//!   `final(self)` the state after.
//! - `invariant I` on a loop: holds before the loop and after every
//!   iteration. Verus proves the loop by checking those two facts once,
//!   symbolically, instead of unrolling it.
//! - `decreases e`: a natural number that strictly decreases each iteration.
//!   A natural number cannot decrease forever, so the loop terminates. This
//!   is how termination (R4.6) is proved rather than hoped for.
//!
//! Besides the explicit contract, Verus checks implicitly that no arithmetic
//! overflows and nothing panics in the opted-in code.
//!
//! # What is established, and what is not
//!
//! | claim | evidence |
//! |---|---|
//! | `step` preserves `current <= limit`, advances by exactly one with the specified classification, or reports completion without changing state | Verus (contract below); Lean `FizzBuzzRefinement.step_correct`; Kani `step_safe_and_correct_for_all_states` |
//! | `sequence(n)` has length `n` and element `i` is the classification of `i + 1`; it terminates | Verus; Lean `sequence_correct` (for `n <= Usize.max`); Kani up to `n = 6` |
//! | no overflow, no panic | Verus; Lean (Aeneas' `u64` fails on overflow and the theorems say "returns `ok`"); Kani |
//!
//! Not established: that the CLI prints these values correctly (`cli.rs`,
//! tested only), and nothing about memory for huge `n` in `sequence`.
#[cfg(verus_keep_ghost)]
use vstd::prelude::*;

#[cfg(verus_keep_ghost)]
use crate::classify::classify_spec;
use crate::classify::{classify, Classification};

/// Walks through `1..=limit`, one number per [`step`](Generator::step).
///
/// Invariant (see the module documentation): `current <= limit`.
#[cfg_attr(verus_keep_ghost, verus_verify)]
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Generator {
    /// The last number processed; 0 before the first step.
    pub current: u64,
    /// N, the last number to process.
    pub limit: u64,
}

#[cfg_attr(verus_keep_ghost, verus_verify)]
impl Generator {
    /// Start before 1. The postcondition is what makes the invariant hold
    /// initially: `current == 0 <= limit` for every `limit`.
    #[cfg_attr(verus_keep_ghost, verus_spec(g =>
        ensures g.current == 0, g.limit == limit,
    ))]
    pub fn new(limit: u64) -> Generator {
        Generator { current: 0, limit }
    }

    /// Process the next number, or return `None` once `limit` has been processed.
    ///
    /// Contract, case by case: the precondition is the invariant; the first
    /// two postconditions preserve it; the third is "advance by exactly one
    /// and return the specified classification of the new number" (so no
    /// number is skipped, repeated or reordered); the fourth is "once done,
    /// nothing changes" (no transition after completion). The increment is
    /// guarded by `current < limit`, which is why Verus can prove it does not
    /// overflow.
    #[cfg_attr(verus_keep_ghost, verus_spec(r =>
        requires old(self).current <= old(self).limit,
        ensures
            final(self).limit == old(self).limit,
            final(self).current <= final(self).limit,
            old(self).current < old(self).limit ==>
                final(self).current == old(self).current + 1
                && r == Some(classify_spec(final(self).current)),
            old(self).current == old(self).limit ==>
                final(self).current == old(self).current && r.is_none(),
    ))]
    pub fn step(&mut self) -> Option<Classification> {
        if self.current < self.limit {
            self.current += 1;
            Some(classify(self.current))
        } else {
            None
        }
    }
}

/// All classifications for `1..=n`, in ascending order (R3).
///
/// Used by tests and verifiers as the whole-sequence view; the CLI streams
/// [`Generator::step`] instead. The loop annotation is the proof: the
/// invariant says "`v` holds exactly the classifications of `1..=current`";
/// at exit `current == n` (the loop's `ensures`), so `v` is the full
/// sequence; `n - current` decreases each iteration, so the loop ends.
/// The loop `ensures` is needed because with `while let` the exit condition
/// (`step` returned `None`) is not otherwise available after the loop.
#[cfg_attr(verus_keep_ghost, verus_spec(v =>
    ensures
        v.len() == n,
        forall|i: int| 0 <= i < v.len() ==> v[i] == classify_spec((i + 1) as u64),
))]
pub fn sequence(n: u64) -> Vec<Classification> {
    let mut g = Generator::new(n);
    let mut v = Vec::new();
    #[cfg_attr(verus_keep_ghost, verus_spec(
        invariant
            g.limit == n,
            g.current <= n,
            v.len() == g.current,
            forall|i: int| 0 <= i < v.len() ==> v[i] == classify_spec((i + 1) as u64),
        ensures
            g.current == n,
        decreases n - g.current,
    ))]
    while let Some(c) = g.step() {
        v.push(c);
    }
    v
}
