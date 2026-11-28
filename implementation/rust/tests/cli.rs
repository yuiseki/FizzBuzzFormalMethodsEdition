//! Example-based tests of the command line binary (SPECIFICATION.md R4).
use std::process::{Command, Output};

fn run(args: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_fizzbuzz"))
        .args(args)
        .output()
        .unwrap()
}

#[test]
fn fifteen() {
    let o = run(&["15"]);
    assert_eq!(o.status.code(), Some(0));
    assert_eq!(
        String::from_utf8(o.stdout).unwrap(),
        "1\n2\nFizz\n4\nBuzz\nFizz\n7\n8\nFizz\nBuzz\n11\nFizz\n13\n14\nFizzBuzz\n"
    );
    assert!(o.stderr.is_empty());
}

#[test]
fn zero_prints_nothing() {
    let o = run(&["0"]);
    assert_eq!(o.status.code(), Some(0));
    assert!(o.stdout.is_empty());
}

#[test]
fn leading_zeros_accepted() {
    assert_eq!(run(&["003"]).stdout, b"1\n2\nFizz\n");
}

#[test]
fn invalid_inputs_exit_2_without_stdout() {
    for args in [
        &[][..],
        &["-1"],
        &["+3"],
        &[" 3"],
        &["3 "],
        &["3.0"],
        &["abc"],
        &[""],
        &["0x10"],
        &["18446744073709551616"],
        &["1", "2"],
    ] {
        let o = run(args);
        assert_eq!(o.status.code(), Some(2), "args {args:?}");
        assert!(o.stdout.is_empty(), "args {args:?}");
        assert!(String::from_utf8(o.stderr)
            .unwrap()
            .starts_with("fizzbuzz: "));
    }
}

#[test]
fn max_u64_is_accepted() {
    // Only check that parsing succeeds and output starts correctly; the full
    // output (2^64 - 1 lines) cannot be produced in a test.
    let mut child = Command::new(env!("CARGO_BIN_EXE_fizzbuzz"))
        .arg("18446744073709551615")
        .stdout(std::process::Stdio::piped())
        .spawn()
        .unwrap();
    let mut buf = [0u8; 9];
    use std::io::Read;
    child.stdout.as_mut().unwrap().read_exact(&mut buf).unwrap();
    assert_eq!(&buf, b"1\n2\nFizz\n");
    child.kill().unwrap();
    child.wait().unwrap();
}
