module

public import FizzBuzzSpec.Sequence

/-!
# Rendering and the output text (SPECIFICATION.md R2, R4.3)

The mathematical definition of the text the program prints. It completes
the specification, but note the limit: **no proof connects these definitions
to the Rust `render` or CLI.** Aeneas does not translate string formatting
here, so R2 and R4.3 are checked on the Rust side by Kani (bounded) and by
tests only. Concrete outputs are proved in `spec/lean/FizzBuzzExamples.lean`.
-/

@[expose] public section

namespace FizzBuzzSpec

/-- The text of one output line, without the line terminator (R2). -/
def render : Classification → String
  | .fizz => "Fizz"
  | .buzz => "Buzz"
  | .fizzBuzz => "FizzBuzz"
  | .number n => toString n

/-- The whole standard output for `N`: one line per element, each terminated
by a single `'\n'`. For `N = 0` the output is empty. -/
def output (N : ℕ) : String :=
  String.join ((fizzbuzzSeq N).map (fun c => render c ++ "\n"))

/-- For `N = 0` the program prints nothing (R3.3, R4.3). -/
theorem output_zero : output 0 = "" := by simp [output, fizzbuzzSeq]

end FizzBuzzSpec
