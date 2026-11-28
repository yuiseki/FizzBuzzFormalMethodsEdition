//! Classification of one number: the heart of FizzBuzz (SPECIFICATION.md R1).
//!
//! # Why this file is special
//!
//! This is the one file that every verification method in the repository
//! reads, byte for byte: Cargo compiles it, Charon/Aeneas translate it into
//! Lean, Verus proves its annotations, Kani model-checks it, and the tests run
//! it. Nothing is copied or re-implemented for a verifier, so there is no
//! "verified copy" whose equivalence to the real code would need its own
//! argument ([ADR 0001](../../../docs/adr/0001-one-rust-source-for-three-verifiers.md)).
//!
//! # How one file serves four tools
//!
//! Verus needs specifications, which plain Rust cannot express. They are
//! written as `#[cfg_attr(verus_keep_ghost, ...)]` attributes and a
//! `#[cfg(verus_keep_ghost)]` block. Verus compiles with that `cfg` set;
//! Cargo, Charon and Kani compile without it, so for them the attributes and
//! the block do not exist and no dependency on Verus is added. The
//! specifications are *ghost* code: they are checked, then erased.
//!
//! # What is established about `classify`, and by whom
//!
//! | evidence | scope |
//! |---|---|
//! | Lean theorem `FizzBuzzRefinement.classify_correct` (via Aeneas) | every `u64`; no panic |
//! | Verus: the `ensures` clauses below | every `u64`; no overflow or division by zero |
//! | Kani: `classify_correct_for_all_u64` | every `u64`, bit-precisely |
//! | Proptest, unit tests, Quint Connect | sampled inputs |
//!
//! Not established here: anything about text (that is `render.rs`).
#[cfg(verus_keep_ghost)]
use vstd::prelude::*;

/// The result of classifying a number.
///
/// An algebraic data type (a closed set of alternatives, some carrying data)
/// rather than a `String`, for three reasons:
///
/// - **Specifications can talk about it.** "The result is `FizzBuzz`" is a
///   statement about one of four cases. "The result is the string
///   `"FizzBuzz"`" would drag string formatting into every proof.
/// - **Mistakes are separated.** A wrong *decision* (calling 6 `Buzz`) and a
///   wrong *spelling* (`"Fiz"`) are different bugs, found by different
///   checks; [`render`](mod@crate::render) owns the spelling.
/// - **Exhaustiveness is checked by the compiler.** Every `match` on it must
///   handle all four cases, mirroring the theorem that the four cases cover
///   every number (`classification_exhaustive` in
///   `spec/lean/FizzBuzzSpec/Classification.lean`).
///
/// `Number` carries the number itself, which is why the *full* result is not
/// periodic even though the *case* is (see `spec/lean/FizzBuzzSpec/Period.lean`).
#[cfg_attr(verus_keep_ghost, verus_verify)]
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Classification {
    Fizz,
    Buzz,
    FizzBuzz,
    Number(u64),
}

// The requirement R1, transcribed for Verus. A `spec fn` is a mathematical
// function: it is never compiled or executed, only used inside specifications.
// It is deliberately written with `% 3` and `% 5`, the way SPECIFICATION.md
// states the rule, while the executable code below tests `% 15`. Verus must
// therefore establish that "divisible by 15" and "divisible by 3 and by 5"
// coincide on every u64 instead of comparing two identical texts.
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

/// Classify `n` according to SPECIFICATION.md R1.
///
/// The function is total on `u64`: every value, including `0` (divisible by
/// everything, hence `FizzBuzz`) and `u64::MAX` (which happens to be a
/// multiple of 15), has a result, and no input panics.
///
/// The Verus postcondition (`ensures`) is the contract checked on every call
/// path: one "if and only if" (`<==>`) per case, so the clauses say both that
/// each case is reached when it should be and *only* then, plus equality
/// with `classify_spec`. Arithmetic in `ensures` is mathematical, but `%` by
/// a nonzero constant on `u64` cannot overflow, so the executable code and
/// the specification agree on every input; Verus checks that too.
///
/// Why the order of the tests matters: FizzBuzz must be tested before Fizz
/// and Buzz, because 15 is also divisible by 3. Swapping them is mutant M01
/// in `tests/mutation/mutants.json`; every method detects it.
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
