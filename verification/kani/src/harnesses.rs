//! Kani harnesses. Kani also checks, in every harness and every function it
//! reaches, the absence of arithmetic overflow, division by zero, panics
//! (including `unwrap`/index out of bounds) and undefined behavior.
//!
//! Scope of each harness is stated in its doc comment. "Unbounded" means the
//! input is any value of its machine type (no loop unwinding is involved).
use fizzbuzz::{classify, render, sequence, Classification, Generator};

/// Independent oracle: the requirement R1, written with `% 3` and `% 5`
/// (the implementation uses `% 15`).
fn oracle(n: u64) -> Classification {
    match (n % 3 == 0, n % 5 == 0) {
        (true, true) => Classification::FizzBuzz,
        (true, false) => Classification::Fizz,
        (false, true) => Classification::Buzz,
        (false, false) => Classification::Number(n),
    }
}

/// R1, unbounded: for every u64, `classify` agrees with the oracle and does not panic.
#[kani::proof]
fn classify_correct_for_all_u64() {
    let n: u64 = kani::any();
    assert_eq!(classify(n), oracle(n));
}

/// R1 boundary values: 0, 1, 3, 5, 15, u64::MAX (= 3·5·17·257·641·65537·6700417, a multiple of 15).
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

/// R5 boundary: the last representable number is processed, then the generator stops.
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

/// R5: `Generator::new` establishes the invariant `current <= limit` for every limit.
#[kani::proof]
fn new_establishes_invariant() {
    let limit: u64 = kani::any();
    let g = Generator::new(limit);
    assert!(g.current <= g.limit);
    assert_eq!(g.current, 0);
}

/// R3, BOUNDED: for every n <= 6 the sequence has length n and element i is
/// the oracle's classification of i + 1. Loop unwinding bound: 8.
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
