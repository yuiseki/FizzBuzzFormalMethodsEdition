# ADR 0001: One Rust source for Aeneas, Verus and Kani

Status: accepted (2026-11-28)

## Context

Aeneas (via Charon), Verus and Kani each pin a different Rust toolchain
(nightly-2026-11-25, 1.100.0, nightly-2026-08-21). Verus normally requires
code to be written inside its `verus!` macro, which ordinary `cargo build`
cannot compile without Verus' crates. Keeping a separate copy per verifier
would leave the equivalence of the copies unverified.

## Decision

`implementation/rust/src/classify.rs` and `sequence.rs` are plain Rust and are
consumed verbatim by all three tools and by Cargo:

- Verus specifications are attached with
  `#[cfg_attr(verus_keep_ghost, verus_spec(...))]` and
  `#[cfg_attr(verus_keep_ghost, verus_verify)]`; the Verus-only specification
  function `classify_spec` sits in a `#[cfg(verus_keep_ghost)] verus! { ... }`
  block. Verus sets `cfg(verus_keep_ghost)`; Cargo, Charon and Kani do not,
  so they see plain Rust with no extra dependency.
- `verification/verus/main.rs` includes the two files with `#[path = ...]`.
- Charon is pointed at the crate with `--start-from` for exactly
  `classify`, `Generator`, `sequence`.
- Kani harnesses live in a separate crate that depends on the implementation.

## Consequences

- No adapter and no copied implementation: all three verifiers and the tests
  check the same text. Verified on 2026-11-28 with the pinned versions
  (Verus: 7 verified; Aeneas: Lean model generated and proved; Kani: 8 harnesses).
- The three tools still compile that text with three different rustc
  frontends, and the shipped binary is built with a fourth (1.89.0). This is
  recorded in TRUSTED_COMPUTING_BASE.md.
- `while let` loops need a loop `ensures` clause in Verus (the exit condition
  of `while let` is not otherwise available after the loop).
- New Verus releases use `final(self)` instead of `self` for the post-state
  of `&mut self` in `ensures`.
