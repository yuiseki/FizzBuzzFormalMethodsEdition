import FizzBuzzSpec

/-!
# Concrete outputs, proved

`output 15 = "1\n2\nFizz…"` looks like a unit test, but it is a theorem:
the kernel checks it by *definitional unfolding* (`rfl`: both sides reduce to
the same value), with no compiled code involved. It is a sanity check that
the specification produces the familiar output.

This file is not a `module` (unlike `FizzBuzzSpec`), because core's `String`
internals are not exposed to module files and `rfl` on whole strings fails
there; see docs/adr/0006. `native_decide` would work but adds the axiom
`Lean.ofReduceBool` (trusting the compiler), which the axiom audit forbids.
-/

namespace FizzBuzzSpec.Examples

open FizzBuzzSpec

theorem output_fifteen : output 15 =
    "1\n2\nFizz\n4\nBuzz\nFizz\n7\n8\nFizz\nBuzz\n11\nFizz\n13\n14\nFizzBuzz\n" := by
  rfl

theorem lines_thirty_tail : ((fizzbuzzSeq 30).map render).drop 25 =
    ["26", "Fizz", "28", "29", "FizzBuzz"] := by
  rfl

end FizzBuzzSpec.Examples
