//! FizzBuzz Formal Methods Edition: reference implementation.
//!
//! Four responsibilities, four modules:
//!
//! | module | responsibility | how it is checked |
//! |---|---|---|
//! | [`classify`](mod@classify) | number → [`Classification`] | proved (Lean via Aeneas, Verus), model-checked for all `u64` (Kani), tested |
//! | [`sequence`](mod@sequence) | walking through `1..=N` | proved (Lean via Aeneas, Verus), Kani (one step: all states; whole sequence: n ≤ 6), tested |
//! | [`render`](mod@render) | [`Classification`] → text | Kani (words; numbers < 1000), tested |
//! | [`cli`], `main.rs` | arguments, exit codes, writing lines | tested only |
//!
//! The split follows the verification boundary, not taste. The verifiers
//! handle pure computation on integers and enums well; strings, formatting
//! and I/O are where their support (and Aeneas' translation) ends. Keeping
//! decisions in `classify`/`sequence` and text/I/O elsewhere makes the
//! verified part as large as possible and the unverified part as thin as
//! possible, and makes the boundary visible in the module list.
//!
//! Start reading at [`classify`](mod@classify). Requirements: `SPECIFICATION.md`;
//! what is and is not guaranteed overall: `ASSURANCE_CASE.md`.
#![forbid(unsafe_code)]

pub mod classify;
pub mod cli;
pub mod render;
pub mod sequence;

pub use classify::{classify, Classification};
pub use render::render;
pub use sequence::{sequence, Generator};
