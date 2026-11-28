//! Command line interface logic (SPECIFICATION.md R4).
//!
//! This module is **tested, not verified**: no verifier in this repository
//! reads it (Verus and Aeneas are not pointed at it; Kani has no harness for
//! it). Its correctness rests on `implementation/rust/tests/cli.rs` and the
//! Proptest properties `parse_*` and `output_format`. It is kept free of
//! process-global state (`std::env`, `std::process`) so that those tests can
//! call it directly; `main.rs` only wires it to the real arguments and stdout.
//!
//! The mutation experiment shows the consequence: defects here (mutants M12,
//! M13) are visible only to tests (`tests/mutation/README.md`).
use std::io::{self, Write};

use crate::{render, Generator};

pub const USAGE: &str = "usage: fizzbuzz N    (N: decimal integer, 0 <= N <= 18446744073709551615)";

/// Exit codes (R4.4).
pub const EXIT_OK: u8 = 0;
pub const EXIT_IO_ERROR: u8 = 1;
pub const EXIT_USAGE: u8 = 2;

/// Accept exactly one argument made of one or more ASCII digits whose value
/// fits in `u64` (R4.1, R4.2).
///
/// The explicit digit check comes before `parse` because `u64::from_str`
/// alone would accept a leading `+`, which R4.5 rejects. Values above
/// `u64::MAX` are rejected rather than wrapped (R4.5, R5.2).
pub fn parse_limit(args: &[String]) -> Result<u64, String> {
    match args {
        [arg] if !arg.is_empty() && arg.bytes().all(|b| b.is_ascii_digit()) => arg
            .parse::<u64>()
            .map_err(|_| format!("N is out of range: {arg}")),
        [arg] => Err(format!("N is not a non-negative decimal integer: {arg:?}")),
        _ => Err(String::from("expected exactly one argument")),
    }
}

/// Write the lines for `1..=limit`, each followed by `\n` (R4.3).
///
/// Streams [`Generator::step`] (verified) through [`render()`](crate::render()) (bounded-checked
/// and tested); memory use does not depend on `limit` (R5.4). The loop itself
/// is not verified: that it neither drops nor repeats a line relies on its
/// simplicity and on the `output_format` property test.
pub fn write_output<W: Write>(limit: u64, out: &mut W) -> io::Result<()> {
    let mut g = Generator::new(limit);
    while let Some(c) = g.step() {
        writeln!(out, "{}", render(c))?;
    }
    out.flush()
}
