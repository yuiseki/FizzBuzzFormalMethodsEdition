//! Command line entry point: wires arguments and standard streams to `cli`.
use std::io::{self, BufWriter};
use std::process::ExitCode;

use fizzbuzz::cli::{parse_limit, write_output, EXIT_IO_ERROR, EXIT_USAGE, USAGE};

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let limit = match parse_limit(&args) {
        Ok(n) => n,
        Err(msg) => {
            eprintln!("fizzbuzz: {msg}\n{USAGE}");
            return ExitCode::from(EXIT_USAGE);
        }
    };
    let mut out = BufWriter::new(io::stdout().lock());
    match write_output(limit, &mut out) {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("fizzbuzz: write error: {e}");
            ExitCode::from(EXIT_IO_ERROR)
        }
    }
}
