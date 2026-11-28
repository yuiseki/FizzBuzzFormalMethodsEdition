/-
  Rendering (R2): a separate responsibility from classification.
-/
module

public import FizzBuzzSpec.Sequence

@[expose] public section

namespace FizzBuzzSpec

/-- The text of one output line, without the line terminator. -/
def render : Classification → String
  | .fizz => "Fizz"
  | .buzz => "Buzz"
  | .fizzBuzz => "FizzBuzz"
  | .number n => toString n

/-- The whole standard output for `N`: one line per element, each terminated
by a single `'\n'`. For `N = 0` the output is empty. -/
def output (N : ℕ) : String :=
  String.join ((fizzbuzzSeq N).map (fun c => render c ++ "\n"))

theorem output_zero : output 0 = "" := by simp [output, fizzbuzzSeq]

end FizzBuzzSpec
