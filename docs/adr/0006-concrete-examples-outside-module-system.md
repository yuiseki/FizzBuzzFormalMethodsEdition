# ADR 0006: Whole-string examples live in a non-module Lean library

Status: accepted (2026-11-28)

`theorem output_fifteen : output 15 = "1\n2\nFizz…"` is proved by `rfl` in a
non-module file (`spec/lean/FizzBuzzExamples.lean`). The same `rfl`
fails inside a `module` file, because core's `String` internals are not
exposed to the module system there; `decide` does not reduce either, and
`native_decide` is not used because it adds the axiom `Lean.ofReduceBool`.
The specification itself (`FizzBuzzSpec`) uses the module system as Mathlib
recommends.
