//! Kani harnesses: bit-precise model checking of the Rust implementation.
//!
//! # How Kani checks "every u64" without running 2^64 inputs
//!
//! A *harness* looks like a test, but `kani::any::<u64>()` does not pick a
//! value: it introduces a *symbolic* value standing for all 2^64 of them at
//! once. Kani compiles the harness and everything it calls into a program for
//! CBMC, which executes it *symbolically*: each variable holds a formula over
//! the symbolic inputs instead of a number, and each branch is followed with
//! its condition recorded. Every `assert!` (and every implicit check, see
//! below) becomes the question "is there an input that makes this false?",
//! encoded as a Boolean formula and handed to a SAT solver. "No" is a proof
//! for all inputs; "yes" comes with a concrete counterexample
//! (`counterexamples/kani_concrete_playback.txt` shows one).
//!
//! *Bit-precise* means `u64` is modelled as 64 bits with exactly Rust's
//! semantics: `%` is unsigned remainder, `+` overflows at 2^64. That is why
//! Kani can show the *absence* of overflow, which a model over mathematical
//! integers (Lean's ℕ, Quint's `int`) cannot even express.
//!
//! Besides the explicit `assert!`s, Kani checks in every function it reaches:
//! arithmetic overflow, division by zero, panics (including out-of-bounds
//! indexing and failed `unwrap`), and undefined behavior.
//!
//! # The three tools of a harness
//!
//! - `kani::any()` — "for all values": a universally quantified input.
//! - `kani::assume(c)` — restrict to inputs satisfying `c`. Every assumption
//!   narrows what is proved; a false assumption would make a harness pass
//!   vacuously. The only one here is the generator invariant, justified
//!   below and in TRUSTED_COMPUTING_BASE.md.
//! - `assert!` — the property.
//!
//! # Bounded versus unbounded harnesses
//!
//! Loop-free code is checked completely: the harnesses on `classify` and on
//! one `step` cover every value of their inputs. Loops are different: CBMC
//! *unrolls* them a fixed number of times (`#[kani::unwind(k)]`), so a harness
//! with a loop proves its property only for inputs whose loops finish within
//! the bound. Kani adds an *unwinding assertion*: if a loop could run longer
//! than the bound, the harness fails instead of passing silently. Bounded
//! harnesses below say so in their names. The mutation experiment shows the
//! cost: `sequence_correct_up_to_6` cannot see a bug that first appears at 15
//! (mutant M02), while the loop-free harnesses catch it.
//!
//! The harnesses compare against `oracle`, written independently of the
//! implementation. Run with `scripts/kani.sh` (all) or
//! `scripts/kani.sh harnesses::NAME`.
use fizzbuzz::{classify, render, sequence, Classification, Generator};

/// Independent oracle: the requirement R1, written with `% 3` and `% 5` and a
/// `match` on both facts (the implementation uses an `if` chain on `% 15`).
/// If the oracle were a copy of `classify`, every harness would compare the
/// code with itself and could never fail.
fn oracle(n: u64) -> Classification {
    match (n % 3 == 0, n % 5 == 0) {
        (true, true) => Classification::FizzBuzz,
        (true, false) => Classification::Fizz,
        (false, true) => Classification::Buzz,
        (false, false) => Classification::Number(n),
    }
}

/// R1, unbounded: for every u64, `classify` agrees with the oracle and does not
/// panic. One symbolic input covers all 2^64 values; about 40 s on the
/// maintainer's machine. The same claim is a Lean theorem (via Aeneas) and a
/// Verus postcondition; Kani's evidence has a different trusted base (CBMC
/// and a SAT solver, at the bit level).
#[kani::proof]
fn classify_correct_for_all_u64() {
    let n: u64 = kani::any();
    assert_eq!(classify(n), oracle(n));
}

/// R1 boundary values: 0, 1, 3, 5, 15, u64::MAX (= 3·5·17·257·641·65537·6700417,
/// a multiple of 15). Implied by the harness above; kept because concrete
/// expected values document the extremes and fail with readable messages.
#[kani::proof]
fn classify_boundary_values() {
    assert_eq!(classify(0), Classification::FizzBuzz);
    assert_eq!(classify(1), Classification::Number(1));
    assert_eq!(classify(3), Classification::Fizz);
    assert_eq!(classify(5), Classification::Buzz);
    assert_eq!(classify(15), Classification::FizzBuzz);
    assert_eq!(classify(u64::MAX), Classification::FizzBuzz);
    assert_eq!(classify(u64::MAX - 1), Classification::Number(u64::MAX - 1));
}

/// R3/R5, unbounded: one step from any state with `current <= limit` never
/// overflows, and either advances by one with the right classification or
/// reports completion without changing the state.
///
/// Why check one step from *every* state instead of running whole sequences:
/// this is the inductive step of the argument. Together with
/// `new_establishes_invariant` (the base case) it covers every reachable state
/// for every N, without any loop and therefore without any unwind bound. The
/// `assume` is exactly the invariant that the base case establishes and this
/// harness shows is preserved (`g.current <= g.limit` is implied by the
/// assertions on both branches).
#[kani::proof]
fn step_safe_and_correct_for_all_states() {
    let current: u64 = kani::any();
    let limit: u64 = kani::any();
    kani::assume(current <= limit); // the invariant established by Generator::new
    let mut g = Generator { current, limit };
    let r = g.step();
    assert_eq!(g.limit, limit);
    if current < limit {
        assert_eq!(g.current, current + 1);
        assert_eq!(r, Some(oracle(current + 1)));
    } else {
        assert_eq!(g, Generator { current, limit });
        assert_eq!(r, None);
    }
}

/// R5 boundary: the last representable number is processed, then the
/// generator stops. This is where an off-by-one in the loop bound turns into an
/// overflow (mutant M04).
#[kani::proof]
fn step_at_u64_max() {
    let mut g = Generator {
        current: u64::MAX - 1,
        limit: u64::MAX,
    };
    assert_eq!(g.step(), Some(Classification::FizzBuzz));
    assert_eq!(g.current, u64::MAX);
    assert_eq!(g.step(), None);
    assert_eq!(g.current, u64::MAX);
}

/// R5: `Generator::new` establishes the invariant `current <= limit` for every
/// limit (the base case for `step_safe_and_correct_for_all_states`).
#[kani::proof]
fn new_establishes_invariant() {
    let limit: u64 = kani::any();
    let g = Generator::new(limit);
    assert!(g.current <= g.limit);
    assert_eq!(g.current, 0);
}

/// R3, BOUNDED: for every n <= 6 the sequence has length n and element i is
/// the oracle's classification of i + 1. Loop unwinding bound: 8.
///
/// Checks the vector-building loop of `sequence` itself, which the step
/// harnesses do not reach. The bound keeps CBMC's formula small; 6 was chosen
/// to cover Fizz (3) and Buzz (5) but, as the mutation experiment shows, not
/// FizzBuzz (15). Raising it costs solver time and memory quickly.
#[kani::proof]
#[kani::unwind(8)]
fn sequence_correct_up_to_6() {
    let n: u64 = kani::any();
    kani::assume(n <= 6);
    let v = sequence(n);
    assert_eq!(v.len() as u64, n);
    let mut i = 0usize;
    while i < v.len() {
        assert_eq!(v[i], oracle(i as u64 + 1));
        i += 1;
    }
}

/// R2: the three fixed words.
#[kani::proof]
fn render_words() {
    assert_eq!(render(Classification::Fizz), "Fizz");
    assert_eq!(render(Classification::Buzz), "Buzz");
    assert_eq!(render(Classification::FizzBuzz), "FizzBuzz");
}

/// R2, BOUNDED: numbers below 1000 render as their decimal digits, no sign,
/// no leading zero. Loop unwinding bound: 5 (formatting loops over digits).
/// The only formal evidence about `render` for numbers; beyond 1000 it is
/// tested only.
#[kani::proof]
#[kani::unwind(5)]
fn render_number_below_1000() {
    let n: u64 = kani::any();
    kani::assume(n < 1000);
    let s = render(Classification::Number(n));
    let b = s.as_bytes();
    assert!(!b.is_empty() && b.len() <= 3);
    assert!(b.len() == 1 || b[0] != b'0');
    let mut value = 0u64;
    let mut i = 0;
    while i < b.len() {
        assert!(b[i].is_ascii_digit());
        value = value * 10 + (b[i] - b'0') as u64;
        i += 1;
    }
    assert_eq!(value, n);
}
