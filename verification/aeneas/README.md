# Aeneas: from the Rust source to a Lean proof

This directory connects the Rust implementation to the mathematical
specification in `spec/lean`. It is the only place where a *proof* (not a
test, not a bounded check) speaks about the Rust code.

```
implementation/rust/src/{classify,sequence}.rs
        │  Charon: rustc MIR → LLBC (a cleaned-up Rust IR)
        ▼
        │  Aeneas: LLBC → pure Lean functions
        ▼
lean/Fizzbuzz.lean            (generated; never edited by hand)
        │
        │  proofs/FizzBuzzRefinement/Correctness.lean
        ▼
spec/lean/FizzBuzzSpec        (independent mathematical specification)
```

Regenerate with `scripts/aeneas_extract.sh`; check that the committed file is
exactly what Aeneas produces today with `scripts/aeneas_extract.sh --check`
(part of `make prove`, ADR 0002).

## Why translate Rust into Lean at all?

Lean can only reason about Lean terms. To prove something about the Rust
function, we need a Lean term that *is* that function. Writing it by hand
would prove a statement about our hand-written copy, and nothing would tie
the copy to the code that runs. Aeneas produces the copy mechanically from
the compiler's own intermediate representation of the code.

## How imperative Rust becomes functional Lean

Read [`lean/Fizzbuzz.lean`](lean/Fizzbuzz.lean) next to the Rust source:

| Rust | generated Lean | why |
|---|---|---|
| `n % 15` | `let i ← n % 15#u64` | `%` on `u64` can panic (division by zero), so it returns `Result U64`; `←` sequences a computation that may fail |
| `self.current += 1` | `let i ← self.current + 1#u64` then `{ self with current := i }` | `+` can overflow, so it may fail; mutation becomes "return a new value" |
| `fn step(&mut self) -> Option<…>` | `step (self) : Result (Option … × Generator)` | a `&mut` argument becomes an extra returned value (Aeneas' *backward function*, here trivially the new state) |
| `while let Some(c) = g.step() { v.push(c) }` | recursive `sequence_loop … partial_fixpoint` | loops become recursion (`-loops-to-rec`); `partial_fixpoint` lets Lean accept a function before termination is known |
| `v.push(c)` | `alloc.vec.Vec.push v c : Result (Vec …)` | fails if the vector would exceed `Usize.max` elements |

`Result α` has three outcomes: `ok x`, `fail e` (a panic in Rust), and `div`
(non-termination). This is the key to what the proofs below can say.

## What "refinement" means here

An implementation *refines* a specification when every observable result it
can produce is one the specification allows. Here the implementation is
deterministic, so the statement is simply

$$\forall n : \mathtt{U64}.\ \mathtt{classify}\ n = \mathtt{ok}\ c \ \wedge\ \mathit{abs}(c) = \mathtt{FizzBuzzSpec.classify}\ n.\mathrm{val}$$

where `abs` (the *abstraction function*) maps implementation values to
specification values: `Number (n : U64)` ↦ `number (n.val : ℕ)`. Note what is
packed into `= ok c`: no panic, no overflow, and termination. The proof file
explains how it is proved; [ASSURANCE_CASE.md](../../ASSURANCE_CASE.md) C2/C3
explains how it is used.

## What must be trusted

The theorem is about `lean/Fizzbuzz.lean`. That this file behaves like the
Rust code rests on Charon, Aeneas, Aeneas' Lean models of `u64` and `Vec`,
and on rustc's MIR. None of these is verified; see
[TRUSTED_COMPUTING_BASE.md](../../TRUSTED_COMPUTING_BASE.md). Aeneas'
design is described in Ho and Protzenko, *Aeneas: Rust Verification by
Functional Translation*, ICFP 2022 ([doi:10.1145/3547647](https://doi.org/10.1145/3547647)).

Not translated: `render.rs`, `cli.rs`, `main.rs`. String formatting and I/O
are outside what is proved here.
