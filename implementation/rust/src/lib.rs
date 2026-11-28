//! FizzBuzz Formal Methods Edition: reference implementation.
//!
//! Responsibilities are split into four modules:
//! - [`classify`]: number -> [`Classification`] (pure, total on `u64`)
//! - [`render`]: [`Classification`] -> text
//! - [`sequence`]: the ordered sequence for `1..=N`
//! - [`cli`] and the binary in `main.rs`: command line parsing and output
//!
//! See `SPECIFICATION.md` at the repository root for the requirements.
#![forbid(unsafe_code)]

pub mod classify;
pub mod cli;
pub mod render;
pub mod sequence;

pub use classify::{classify, Classification};
pub use render::render;
pub use sequence::{sequence, Generator};
