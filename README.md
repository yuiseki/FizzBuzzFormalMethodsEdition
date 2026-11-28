# FizzBuzz Formal Methods Edition

> Enterprise Edition made FizzBuzz complicated.
>
> Formal Methods Edition makes FizzBuzz provably simple.

**The Hello World of modern formal methods.** One ten-line algorithm, checked
with a theorem prover, two Rust verifiers, two model checkers, model-based
and property-based testing, and a mutation experiment that checks the
checkers. The code is the curriculum: every file explains why it exists, what
it guarantees and what it does not, next to the code it describes.

## The program

```rust
pub fn classify(n: u64) -> Classification {
    if n % 15 == 0 {
        Classification::FizzBuzz
    } else if n % 3 == 0 {
        Classification::Fizz
    } else if n % 5 == 0 {
        Classification::Buzz
    } else {
        Classification::Number(n)
    }
}
```

Plus a counter that walks `1..=N` ([`sequence.rs`](implementation/rust/src/sequence.rs)),
rendering ([`render.rs`](implementation/rust/src/render.rs)) and a CLI
([`cli.rs`](implementation/rust/src/cli.rs)). No dependencies, no `unsafe`.

```sh
cargo run -q -p fizzbuzz -- 15
```

## Why so many methods for ten lines?

Because each method answers a different question, and each has blind spots
that another covers. FizzBuzz is small enough that every answer can be
checked by a reader, which is what makes it a good first example.

| method | question it answers | strength of the answer | where to read |
|---|---|---|---|
| Lean 4 + Mathlib | What does "correct" mean, and what follows from it? | proof, all naturals | [`spec/lean`](spec/lean/FizzBuzzSpec/Classification.lean) |
| Aeneas → Lean | Does the Rust code meet that specification? | proof about Aeneas' translation, all `u64` | [`verification/aeneas`](verification/aeneas/README.md) |
| Verus | Does the annotated Rust code meet its contracts? | proof via SMT, all `u64` | [`sequence.rs`](implementation/rust/src/sequence.rs), [`verification/verus`](verification/verus/main.rs) |
| Kani | Is there *any* input that breaks an assertion, overflows or panics? | bit-precise; complete for loop-free code, bounded for loops | [`verification/kani`](verification/kani/src/harnesses.rs) |
| Quint + TLC | Is the printing *process* safe and does it finish, under which assumptions? | exhaustive for N ≤ 30, model only | [`spec/quint`](spec/quint/fizzbuzz.qnt) |
| Quint + Apalache | Same safety question, solved symbolically | bounded (33 steps), model only | same |
| Quint Connect | Do the model and the code describe the same system? | testing (300 traces) | [`tests/model_based`](tests/model_based/tests/quint_connect.rs) |
| Proptest | Do random inputs agree with independent oracles? | testing (4096 cases per property) | [`tests/property_based`](tests/property_based/tests/properties.rs) |
| Mutation testing | Would each check notice a real bug? | experiment | [`tests/mutation`](tests/mutation/README.md) |

## How the pieces fit

```mermaid
flowchart TB
  req[SPECIFICATION.md<br/>requirements R1–R5]
  subgraph math[Mathematics]
    lean[spec/lean<br/>Lean specification + theorems]
  end
  subgraph code[Implementation]
    rust[classify.rs · sequence.rs<br/>one Rust source]
    ui[render.rs · cli.rs · main.rs]
  end
  subgraph model[Process model]
    quint[spec/quint/fizzbuzz.qnt]
  end
  req --> lean
  req --> quint
  req --> rust
  rust -->|Charon + Aeneas| gen[Fizzbuzz.lean<br/>generated]
  gen -->|refinement proof| lean
  rust -->|contracts| verus[Verus]
  rust -->|harnesses| kani[Kani]
  quint -->|TLC · Apalache| mc[model checking]
  quint <-->|trace replay| rust
  rust --- ui
  ui -->|tests| tests[unit · Proptest]
  mut[tests/mutation] -.->|injects defects, checks who notices| code
  mut -.-> model
```

What is a proof, what is a check of the model, what is a test, and what is
trusted: [ASSURANCE_CASE.md](ASSURANCE_CASE.md) and
[TRUSTED_COMPUTING_BASE.md](TRUSTED_COMPUTING_BASE.md).

## Where to start reading

The [code-reading map](docs/learning-path.md) gives an order. Short cuts:

- **Theorem proving:** [Classification.lean](spec/lean/FizzBuzzSpec/Classification.lean)
  (propositions as types, with this project's own theorems) →
  [Correctness.lean](verification/aeneas/proofs/FizzBuzzRefinement/Correctness.lean).
- **Verifying Rust:** [classify.rs](implementation/rust/src/classify.rs) →
  [sequence.rs](implementation/rust/src/sequence.rs) (contracts, invariants,
  overflow) → [harnesses.rs](verification/kani/src/harnesses.rs).
- **Concurrent / distributed systems:** [fizzbuzz.qnt](spec/quint/fizzbuzz.qnt)
  (safety vs liveness, fairness, a negative control) →
  [quint_connect.rs](tests/model_based/tests/quint_connect.rs).
- **Running formal methods in CI:** [scripts/README.md](scripts/README.md) →
  [tests/mutation/README.md](tests/mutation/README.md).

## Running the checks

Requirements: Linux x86_64, `rustup`, `elan`, Java ≥ 17, `curl`, `unzip`,
`tar`, `python3`, `git`, about 10 GB of disk.

```sh
make setup           # pinned tools into .tools/ (versions: scripts/toolchain.env)
make verify          # every required check; writes reports/latest/REPORT.md
make mutation-quick  # the mutation experiment, one mutant per pattern
make mutation-test   # the full mutation experiment (resumable)
```

| target | what runs |
|---|---|
| `make build` | rustfmt, warnings-as-errors build, clippy, rustdoc links, mutants still apply, no `unsafe` |
| `make test` | unit and CLI tests, Proptest, Quint Connect |
| `make prove` | all Lean proofs, axiom audit, Aeneas drift check |
| `make model-check` | Quint typecheck and simulation, Apalache, TLC (safety, liveness, negative control) |
| `make verify-impl` | Verus, Kani |

Every check is recorded as PASS, FAIL, TIMEOUT, UNSUPPORTED or SKIPPED with
its tool version, property, scope and assumptions; `make verify` reports
overall PASS only if every check passed. CI runs the same stages on every
push ([verify.yml](.github/workflows/verify.yml)).

## Results

Last local run, 2026-11-28, commit `e65ae6a` (CI runs the same on every push):

| stage | checks | result |
|---|---|---|
| build | fmt, build, clippy, rustdoc, mutants apply, no `unsafe` | 6 / 6 PASS |
| test | unit + CLI, Proptest (13 properties), Quint Connect (300 traces) | 3 / 3 PASS |
| prove | 26 Lean theorems, axiom audit (only `propext`, `Classical.choice`, `Quot.sound`), Aeneas drift | 3 / 3 PASS |
| model-check | typecheck, simulation, Apalache, TLC safety / termination / every number, negative control (violated, as required) | 7 / 7 PASS |
| verify-impl | Verus (7 verified, 0 errors), Kani (8 harnesses) | 2 / 2 PASS |

Mutation experiment (14 implementation and 9 model mutants, full tables in
[VERIFICATION_MATRIX.md](VERIFICATION_MATRIX.md#2-mutation-detection-matrix)):

- an overflow that occurs only near `u64::MAX` is caught by Kani, Verus and
  Aeneas+Lean and missed by every test suite;
- rendering and CLI defects are caught only by tests (Verus and Aeneas do
  not read that code);
- a wrong definition inside the model is missed by every model checker and
  caught only by replaying the model against the Rust code;
- the equivalent mutant is missed by every behavioral check and breaks the
  Lean proof script, a reminder that proofs follow the code's shape.

## Limits

- **Not proved end to end.** The Lean proof is about the Aeneas translation
  of the code; the binary is compiled by a different rustc than any verifier
  uses. Rendering and the CLI are tested, not verified.
- **Bounded where stated.** TLC covers N ≤ 30, Apalache 33 steps of N ≤ 15,
  Kani's loop harnesses n ≤ 6 and n < 1000; the model checks are about the
  model, not the code.
- **Tests are samples.** The mutation experiment shows real bugs that every
  test suite here misses (overflow near `u64::MAX`).
- **The formal statements are transcriptions** of SPECIFICATION.md;
  whether they say what it means is reviewed, not machine-checked.

## Toolchain (pinned)

| tool | version |
|---|---|
| Lean 4 / Mathlib | v4.36.0 / v4.36.0 |
| Aeneas (Charon 0.1.329) | nightly-2026.11.27-0c19cd5 |
| Verus (Z3 4.16.0) | 0.2026.11.22.1ce6a59 |
| Kani (CBMC 6.11.0) | 0.68.0 |
| Quint / Apalache / TLC | v0.35.0 / v0.63.0 / v1.8.0 |
| quint-connect / Proptest / cargo-mutants | 0.1.2 / 1.9.0 / v27.1.0 |
| Rust | 1.89.0 (CLI), 1.100.0 (Verus), nightly-2026-11-25 (Charon), nightly-2026-08-21 (Kani) |

## Repository map

| path | content |
|---|---|
| [SPECIFICATION.md](SPECIFICATION.md) | requirements, independent of any implementation |
| [ASSURANCE_CASE.md](ASSURANCE_CASE.md) | claims, evidence, gaps, traceability |
| [TRUSTED_COMPUTING_BASE.md](TRUSTED_COMPUTING_BASE.md) | what must be trusted |
| [VERIFICATION_MATRIX.md](VERIFICATION_MATRIX.md) | properties × methods, mutation detection matrix |
| [docs/adr](docs/adr) | design decisions and their alternatives |
| [AGENTS.md](AGENTS.md), [skills/](skills) | procedures for AI agents and contributors |

MIT License, see [LICENSE](LICENSE).
