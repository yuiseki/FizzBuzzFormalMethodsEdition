/-
  Concrete examples of the specification, checked by the kernel (`rfl`).
  These are proofs about specific inputs, not tests run by a program.
-/
import FizzBuzzSpec

namespace FizzBuzzSpec.Examples

open FizzBuzzSpec

theorem output_fifteen : output 15 =
    "1\n2\nFizz\n4\nBuzz\nFizz\n7\n8\nFizz\nBuzz\n11\nFizz\n13\n14\nFizzBuzz\n" := by
  rfl

theorem lines_thirty_tail : ((fizzbuzzSeq 30).map render).drop 25 =
    ["26", "Fizz", "28", "29", "FizzBuzz"] := by
  rfl

end FizzBuzzSpec.Examples
