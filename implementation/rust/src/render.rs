//! Rendering of a classification as text (SPECIFICATION.md R2).
//!
//! Text is kept out of [`classify`](mod@crate::classify) so that every decision
//! can be verified without reasoning about strings. The price is that this
//! function sits outside most of the verification: Verus and Aeneas do not
//! read it. Kani checks the three words and, by bounded checking, numbers
//! below 1000 (`render_words`, `render_number_below_1000`); Proptest checks
//! that randomly sampled `u64` values round-trip through their decimal text. The Lean definition
//! `FizzBuzzSpec.render` states R2 mathematically but is not linked to this
//! code, so for numbers of 1000 and above the evidence is testing only.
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
