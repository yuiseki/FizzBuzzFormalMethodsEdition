# Code-reading map

This is not a textbook. The explanations live in the source files, next to
the code they explain. This page only tells you which file to open next and
what question it answers. Each step assumes the previous ones.

| # | open this file | the question it answers | concepts introduced there |
|---|---|---|---|
| 1 | [SPECIFICATION.md](../SPECIFICATION.md) | What exactly is "correct FizzBuzz", including N = 0, bad input, and 64-bit limits? | requirements with identifiers (R1–R5) |
| 2 | [implementation/rust/src/classify.rs](../implementation/rust/src/classify.rs) | What is being verified? Why is the result an enum, not a string? | algebraic data types; code shared by several verifiers |
| 3 | [implementation/rust/src/sequence.rs](../implementation/rust/src/sequence.rs) | Why does a counter need an invariant? Why worry about overflow in FizzBuzz? | state machines; invariants; Verus `requires`/`ensures`/`invariant`/`decreases` |
| 4 | [spec/lean/FizzBuzzSpec/Classification.lean](../spec/lean/FizzBuzzSpec/Classification.lean) | How can a type be a proposition and a program be a proof? | propositions as types (Curry–Howard); ℕ vs `u64`; independent specification |
| 5 | [spec/lean/FizzBuzzSpec/Period.lean](../spec/lean/FizzBuzzSpec/Period.lean), [Sequence.lean](../spec/lean/FizzBuzzSpec/Sequence.lean) | What else must be true if the spec is right? | universally quantified theorems; proofs by induction; tag vs value periodicity |
| 6 | [scripts/lean/AxiomAudit.lean](../scripts/lean/AxiomAudit.lean) | How do we know no proof cheated? | axioms; `sorry`; what the Lean kernel checks |
| 7 | [verification/aeneas/README.md](../verification/aeneas/README.md), then [Correctness.lean](../verification/aeneas/proofs/FizzBuzzRefinement/Correctness.lean) | How does a Lean proof talk about Rust code? | functional translation; `Result`; refinement; abstraction function |
| 8 | [verification/verus/main.rs](../verification/verus/main.rs) | How does a verifier check annotated Rust directly? | deductive verification; Hoare triples; SMT |
| 9 | [verification/kani/src/harnesses.rs](../verification/kani/src/harnesses.rs) | How can "all 2^64 inputs" be checked without running them? | symbolic execution; bit-precise model checking; bounded vs unbounded |
| 10 | [spec/quint/fizzbuzz.qnt](../spec/quint/fizzbuzz.qnt) | What can go wrong in the *process* of printing, beyond one classification? | state variables; nondeterminism; safety vs liveness; fairness; TLC vs Apalache |
| 11 | [tests/model_based/tests/quint_connect.rs](../tests/model_based/tests/quint_connect.rs) | How do we know the model and the code describe the same thing? | model-based testing; observable state |
| 12 | [tests/property_based/tests/properties.rs](../tests/property_based/tests/properties.rs) | Why still test after proving? | properties vs theorems; independent oracles |
| 13 | [tests/mutation/README.md](../tests/mutation/README.md) | Do the checks actually catch bugs? Which ones catch which? | mutation testing; equivalent mutants; blind spots |
| 14 | [scripts/README.md](../scripts/README.md), [.github/workflows/verify.yml](../.github/workflows/verify.yml) | How is assurance kept, not just obtained once? | pinned toolchains; drift checks; negative controls; result recording |
| 15 | [ASSURANCE_CASE.md](../ASSURANCE_CASE.md), [TRUSTED_COMPUTING_BASE.md](../TRUSTED_COMPUTING_BASE.md), [VERIFICATION_MATRIX.md](../VERIFICATION_MATRIX.md) | What is established in the end, and what is not? | assurance cases; trusted computing base |

## Shortcuts by interest

- *"I only care about theorem proving."* 4 → 5 → 6 → 7.
- *"I write Rust and want to verify it."* 2 → 3 → 8 → 9 → 7.
- *"I design distributed or concurrent systems."* 10 → 11 → 13.
- *"I run CI for a team."* 14 → 13 → 15.

## Running what you read

Every file names the command that checks it. All of them are run by
`make verify`; see the root [README](../README.md#running-the-checks).
