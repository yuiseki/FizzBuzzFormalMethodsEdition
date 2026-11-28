//! Command line interface (SPECIFICATION.md, R4).
use std::io::{self, BufWriter, Write};
use std::process::ExitCode;

use fizzbuzz::{render, Generator};

const USAGE: &str = "usage: fizzbuzz N    (N: decimal integer, 0 <= N <= 18446744073709551615)";

/// Accept exactly one argument made of ASCII digits that fits in `u64`.
fn parse_limit(args: &[String]) -> Result<u64, String> {
    match args {
        [arg] if !arg.is_empty() && arg.bytes().all(|b| b.is_ascii_digit()) => arg
            .parse::<u64>()
            .map_err(|_| format!("N is out of range: {arg}")),
        [arg] => Err(format!("N is not a non-negative decimal integer: {arg:?}")),
        _ => Err(String::from("expected exactly one argument")),
    }
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let limit = match parse_limit(&args) {
        Ok(n) => n,
        Err(msg) => {
            eprintln!("fizzbuzz: {msg}\n{USAGE}");
            return ExitCode::from(2);
        }
    };
    let mut out = BufWriter::new(io::stdout().lock());
    let mut g = Generator::new(limit);
    while let Some(c) = g.step() {
        if let Err(e) = writeln!(out, "{}", render(c)) {
            eprintln!("fizzbuzz: write error: {e}");
            return ExitCode::from(1);
        }
    }
    if let Err(e) = out.flush() {
        eprintln!("fizzbuzz: write error: {e}");
        return ExitCode::from(1);
    }
    ExitCode::SUCCESS
}
