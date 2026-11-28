//! Verus driver: verifies the shared implementation files verbatim.
//!
//! The modules below are the very files built by Cargo
//! (`implementation/rust/src/*.rs`); nothing is copied.
#![feature(proc_macro_hygiene)]
#![allow(unused_imports)]

use vstd::prelude::*;

#[path = "../../implementation/rust/src/classify.rs"]
pub mod classify;
#[path = "../../implementation/rust/src/sequence.rs"]
pub mod sequence;

fn main() {}
