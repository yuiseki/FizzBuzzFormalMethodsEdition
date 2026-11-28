use fizzbuzz::{classify, Classification};

/// For every u64 (symbolic, unbounded within the type): the result matches
/// the divisibility definition written independently below.
#[kani::proof]
fn classify_correct_for_all_u64() {
    let n: u64 = kani::any();
    let by3 = n % 3 == 0;
    let by5 = n % 5 == 0;
    let expected = match (by3, by5) {
        (true, true) => Classification::FizzBuzz,
        (true, false) => Classification::Fizz,
        (false, true) => Classification::Buzz,
        (false, false) => Classification::Number(n),
    };
    assert_eq!(classify(n), expected);
}
