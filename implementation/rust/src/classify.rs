//! Classification of a single number (SPECIFICATION.md, R1).
//!
//! This file is shared verbatim by Cargo, Aeneas (via Charon), Verus and Kani.
//! The `verus_spec` attributes exist only when Verus compiles the file
//! (`cfg(verus_keep_ghost)`); an ordinary build sees plain Rust.
#[cfg(verus_keep_ghost)]
use vstd::prelude::*;

#[cfg_attr(verus_keep_ghost, verus_verify)]
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Classification {
    Fizz,
    Buzz,
    FizzBuzz,
    Number(u64),
}

// Verus-only specification, written with `% 3` and `% 5` only; the
// implementation below uses `% 15`, so the two are not textually identical.
#[cfg(verus_keep_ghost)]
verus! {
pub open spec fn classify_spec(n: u64) -> Classification {
    if n % 3 == 0 && n % 5 == 0 {
        Classification::FizzBuzz
    } else if n % 3 == 0 {
        Classification::Fizz
    } else if n % 5 == 0 {
        Classification::Buzz
    } else {
        Classification::Number(n)
    }
}
}

#[cfg_attr(verus_keep_ghost, verus_spec(r =>
    ensures
        (n % 3 == 0 && n % 5 == 0) <==> r == Classification::FizzBuzz,
        (n % 3 == 0 && n % 5 != 0) <==> r == Classification::Fizz,
        (n % 3 != 0 && n % 5 == 0) <==> r == Classification::Buzz,
        (n % 3 != 0 && n % 5 != 0) <==> r == Classification::Number(n),
        r == classify_spec(n),
))]
pub fn classify(n: u64) -> Classification {
    if n % 15 == 0 {
        Classification::FizzBuzz
    } else if n % 3 == 0 {
        Classification::Fizz
    } else if n % 5 == 0 {
        Classification::Buzz
    } else {
        Classification::Number(n)
    }
}
