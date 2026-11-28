//! Rendering of a classification as text (SPECIFICATION.md, R2).
use crate::classify::Classification;

/// The text of one output line, without the line terminator.
pub fn render(c: Classification) -> String {
    match c {
        Classification::Fizz => String::from("Fizz"),
        Classification::Buzz => String::from("Buzz"),
        Classification::FizzBuzz => String::from("FizzBuzz"),
        Classification::Number(n) => n.to_string(),
    }
}
