//! Command line interface logic (SPECIFICATION.md, R4), kept free of
//! process-global state so that it can be tested and verified.
use std::io::{self, Write};

use crate::{render, Generator};

pub const USAGE: &str = "usage: fizzbuzz N    (N: decimal integer, 0 <= N <= 18446744073709551615)";

/// Exit codes (R4.4).
pub const EXIT_OK: u8 = 0;
pub const EXIT_IO_ERROR: u8 = 1;
pub const EXIT_USAGE: u8 = 2;

/// Accept exactly one argument made of one or more ASCII digits whose value
/// fits in `u64` (R4.1, R4.2).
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
pub fn write_output<W: Write>(limit: u64, out: &mut W) -> io::Result<()> {
    let mut g = Generator::new(limit);
    while let Some(c) = g.step() {
        writeln!(out, "{}", render(c))?;
    }
    out.flush()
}
