//! Verus driver: deductive verification of the shared implementation files.
//!
//! The two modules below are the very files Cargo builds
//! (`implementation/rust/src/classify.rs` and `sequence.rs`), included by
//! path; nothing is copied. Their specifications (`requires`, `ensures`, loop
//! `invariant`, `decreases`) live next to the code they describe, and are
//! explained there: start with the module documentation of `sequence.rs`.
//!
//! # What running Verus on this file establishes
//!
//! `scripts/verus.sh` succeeds only on `verification results:: 7 verified, 0 errors`
//! (as of this commit). Seven functions, each checked against its contract by
//! turning code + contract into verification conditions and having Z3 prove
//! them for *all* inputs: no loop is run, no input is sampled. In addition,
//! every arithmetic operation in those functions is checked not to overflow,
//! and every function not to panic.
//!
//! Ghost code (`spec fn`, `requires`/`ensures`, `old`/`final`, `forall`) is
//! checked and then erased; it never runs. Executable code is the plain Rust
//! that Cargo also compiles. Here the two are physically separated: the ghost
//! parts exist only under `cfg(verus_keep_ghost)`, which Verus sets.
//!
//! # What it does not establish
//!
//! Verus only examines code that opts in (`verus_spec`/`verus_verify`, or
//! `verus!`). `render.rs`, `cli.rs` and `main.rs` are not included here and
//! are not examined. The result also rests on Verus, its `vstd` library and
//! Z3 being correct (TRUSTED_COMPUTING_BASE.md).
//!
//! The same functions are proved again, independently, in Lean via Aeneas
//! (`verification/aeneas`): two verifiers with different trusted bases
//! agreeing makes a bug in either one less likely to go unnoticed.
#![feature(proc_macro_hygiene)]
#![allow(unused_imports)]

use vstd::prelude::*;

#[path = "../../implementation/rust/src/classify.rs"]
pub mod classify;
#[path = "../../implementation/rust/src/sequence.rs"]
pub mod sequence;

fn main() {}
