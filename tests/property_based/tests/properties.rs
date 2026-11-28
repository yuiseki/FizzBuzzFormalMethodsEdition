//! Property-based tests of the specification (SPECIFICATION.md).
//!
//! # A property is not a theorem
//!
//! Each `proptest!` function states a universally quantified claim ("for all
//! `n: u64`, …") and checks it on 4096 randomly generated inputs, shrinking a
//! failure to a small counterexample. Passing means no counterexample was
//! *found*. The Lean theorem `classify_correct` states the same claim and
//! proves it for all 2^64 inputs. Why keep both?
//!
//! - **Different trusted base.** These tests run the real compiled code
//!   (rustc 1.89.0, the compiler that builds the shipped binary). The proofs
//!   are about the Aeneas translation or Verus' view of the code, compiled by
//!   other rustc versions. A test failure here would expose a gap no proof
//!   covers.
//! - **Coverage of the unverified layer.** `render`, `parse_limit` and
//!   `write_output` have no proofs at all; for them this file is the main
//!   evidence (together with `implementation/rust/tests/cli.rs`).
//! - **Cheap and fast**, so it runs on every change, and a counterexample is
//!   easier to read than a failed proof.
//!
//! The mutation experiment also shows where sampling falls short: an overflow
//! that only happens for `n > u64::MAX - 15` (mutant M05) is essentially never
//! sampled and passes here, while Kani, Verus and Aeneas catch it.
//!
//! # Independent oracles
//!
//! A test whose expected value is computed the same way as the code proves
//! nothing: the same mistake appears on both sides. The implementation uses
//! `n % 15`, `n % 3`, `n % 5`; the oracles here do not:
//! * divisibility by 3 is decided by the digit sum of the decimal text,
//! * divisibility by 5 by the last decimal digit,
//! * counts use the closed formulas proved in Lean (`fizz_count`, ...).
use fizzbuzz::cli::{parse_limit, write_output};
use fizzbuzz::{classify, render, sequence, Classification, Generator};
use proptest::prelude::*;

fn digits(n: u64) -> Vec<u32> {
    format!("{n}")
        .chars()
        .map(|c| c.to_digit(10).unwrap())
        .collect()
}
fn div3_by_digit_sum(n: u64) -> bool {
    digits(n).iter().sum::<u32>() % 3 == 0
}
fn div5_by_last_digit(n: u64) -> bool {
    matches!(digits(n).last(), Some(0) | Some(5))
}

#[derive(Debug, PartialEq, Eq, Clone, Copy)]
enum Tag {
    Fizz,
    Buzz,
    FizzBuzz,
    Number,
}
fn tag(c: Classification) -> Tag {
    match c {
        Classification::Fizz => Tag::Fizz,
        Classification::Buzz => Tag::Buzz,
        Classification::FizzBuzz => Tag::FizzBuzz,
        Classification::Number(_) => Tag::Number,
    }
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(4096))]

    // R1: the four cases, each as an iff, against the digit-based oracle.
    #[test]
    fn classification_matches_digit_oracle(n in any::<u64>()) {
        let (d3, d5) = (div3_by_digit_sum(n), div5_by_last_digit(n));
        let c = classify(n);
        prop_assert_eq!(c == Classification::FizzBuzz, d3 && d5);
        prop_assert_eq!(c == Classification::Fizz, d3 && !d5);
        prop_assert_eq!(c == Classification::Buzz, !d3 && d5);
        prop_assert_eq!(c == Classification::Number(n), !d3 && !d5);
    }

    // R1: a Number result always carries the input itself.
    #[test]
    fn number_carries_its_input(n in any::<u64>()) {
        if let Classification::Number(m) = classify(n) { prop_assert_eq!(m, n); }
    }

    // R1: tags are periodic with period 15 (the full result is not).
    #[test]
    fn tag_period_15(n in 0..u64::MAX - 15) {
        prop_assert_eq!(tag(classify(n)), tag(classify(n + 15)));
    }

    // R1: no period below 15 (n = 0 is FizzBuzz, 1..14 are not).
    #[test]
    fn no_smaller_tag_period(p in 1u64..15) {
        prop_assert_ne!(tag(classify(0)), tag(classify(p)));
    }

    // R2: numbers render as canonical decimal text that reads back to the number.
    #[test]
    fn render_number_roundtrip(n in any::<u64>()) {
        let s = render(Classification::Number(n));
        prop_assert!(s.bytes().all(|b| b.is_ascii_digit()));
        prop_assert!(s == "0" || !s.starts_with('0'));
        prop_assert_eq!(s.parse::<u64>().unwrap(), n);
    }

    // R3: length and element-wise correctness of the sequence.
    #[test]
    fn sequence_elementwise(n in 0u64..3000) {
        let v = sequence(n);
        prop_assert_eq!(v.len() as u64, n);
        for (i, c) in v.iter().enumerate() {
            let k = i as u64 + 1;
            let (d3, d5) = (div3_by_digit_sum(k), div5_by_last_digit(k));
            let expected = match (d3, d5) {
                (true, true) => Classification::FizzBuzz,
                (true, false) => Classification::Fizz,
                (false, true) => Classification::Buzz,
                (false, false) => Classification::Number(k),
            };
            prop_assert_eq!(*c, expected);
        }
    }

    // R3: counts equal the closed formulas proved in Lean.
    #[test]
    fn counts_match_proved_formulas(n in 0u64..5000) {
        let v = sequence(n);
        let count = |t: Tag| v.iter().filter(|c| tag(**c) == t).count() as u64;
        prop_assert_eq!(count(Tag::Fizz), n / 3 - n / 15);
        prop_assert_eq!(count(Tag::Buzz), n / 5 - n / 15);
        prop_assert_eq!(count(Tag::FizzBuzz), n / 15);
        prop_assert_eq!(count(Tag::Number), n - n / 3 - n / 5 + n / 15);
    }

    // R3/R5: a generator near the top of u64 finishes without overflow.
    #[test]
    fn generator_near_u64_max(k in 0u64..64) {
        let start = u64::MAX - k;
        let mut g = Generator { current: start, limit: u64::MAX };
        let mut steps = 0u64;
        let mut last = start;
        while let Some(c) = g.step() {
            steps += 1;
            prop_assert_eq!(g.current, last + 1);
            prop_assert_eq!(tag(c), tag(classify(g.current)));
            last = g.current;
        }
        prop_assert_eq!(steps, k);
        prop_assert_eq!(g.step(), None);
    }

    // R4: every u64 written in decimal (optionally zero-padded) is accepted.
    #[test]
    fn parse_accepts_decimal_u64(n in any::<u64>(), zeros in 0usize..3) {
        let arg = format!("{}{}", "0".repeat(zeros), n);
        prop_assert_eq!(parse_limit(&[arg]), Ok(n));
    }

    // R4: values above u64::MAX are rejected.
    #[test]
    fn parse_rejects_out_of_range(extra in 1u128..=u64::MAX as u128) {
        let arg = (u64::MAX as u128 + extra).to_string();
        prop_assert!(parse_limit(&[arg]).is_err());
    }

    // R4: anything containing a non-digit (signs, spaces, letters, '-') is rejected.
    #[test]
    fn parse_rejects_non_digits(s in "\\PC*") {
        prop_assume!(s.is_empty() || !s.bytes().all(|b| b.is_ascii_digit()));
        prop_assert!(parse_limit(&[s]).is_err());
    }

    // R4: argument count other than one is rejected.
    #[test]
    fn parse_rejects_wrong_arity(
        args in prop_oneof![Just(0usize), 2usize..6]
            .prop_flat_map(|len| prop::collection::vec("[0-9]{1,3}", len))
    ) {
        prop_assert!(args.len() != 1);
        prop_assert!(parse_limit(&args).is_err());
    }

    // R4: the output is the lines joined by '\n', with a final '\n' (empty for N = 0).
    #[test]
    fn output_format(n in 0u64..2000) {
        let mut buf = Vec::new();
        write_output(n, &mut buf).unwrap();
        let text = String::from_utf8(buf).unwrap();
        prop_assert!(text.is_ascii());
        prop_assert_eq!(text.is_empty(), n == 0);
        if n > 0 { prop_assert!(text.ends_with('\n') && !text.ends_with("\n\n")); }
        let lines: Vec<&str> = text.lines().collect();
        prop_assert_eq!(lines.len() as u64, n);
        for (i, line) in lines.iter().enumerate() {
            let k = i as u64 + 1;
            let expected = match (div3_by_digit_sum(k), div5_by_last_digit(k)) {
                (true, true) => "FizzBuzz".to_string(),
                (true, false) => "Fizz".to_string(),
                (false, true) => "Buzz".to_string(),
                (false, false) => k.to_string(),
            };
            prop_assert_eq!(*line, expected.as_str());
        }
    }
}
