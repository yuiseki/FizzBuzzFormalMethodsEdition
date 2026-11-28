# FizzBuzz Formal Methods Edition

> Enterprise Edition made FizzBuzz complicated.
>
> Formal Methods Edition makes FizzBuzz provably simple.

One ten-line algorithm, checked by every mainstream kind of formal method
that can be run today, with an honest account of what each check does and
does not establish. It is also meant as a hands-on course in modern formal
methods for software engineers: start with [docs/learning-path.md](docs/learning-path.md).

## The implementation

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

The rest of `implementation/rust` is a small generator (`sequence.rs`),
rendering (`render.rs`) and a CLI (`cli.rs`, `main.rs`). No dependencies, no
`unsafe`. The same `classify.rs` and `sequence.rs` are read verbatim by Cargo,
Verus, Aeneas and Kani ([ADR 0001](docs/adr/0001-one-rust-source-for-three-verifiers.md)).

```sh
cargo run -q -p fizzbuzz -- 15
```

## What is established, at a glance

| claim | strongest evidence | kind |
|---|---|---|
| The specification is exhaustive, exclusive, deterministic; tag period exactly 15; counts `⌊N/3⌋−⌊N/15⌋` etc. | Lean 4 + Mathlib theorems | proof |
| `classify` meets the spec for every `u64`, never panics | Lean proof about the Aeneas translation; Verus; Kani over all `u64` | proof (relative to Aeneas / Verus); bit-precise symbolic check |
| The generator produces exactly `1..N` in order, terminates, never overflows | Lean (Aeneas) and Verus proofs; Kani for every state of one step | proof; symbolic check |
| The process model never writes a wrong, duplicate, out-of-order, out-of-range or modified line, completes with N lines, and terminates under fairness | TLC (all states, N ≤ 30); Apalache (33 steps, N ≤ 15) | exhaustive / bounded model checking of the model |
| The implementation behaves like the model | Quint Connect trace replay | testing |
| Rendering and CLI behave as specified | unit tests, Proptest; Kani for numbers < 1000 | testing; bounded check |
| The checks catch real defects | 14 + 9 injected mutants, results in [VERIFICATION_MATRIX.md](VERIFICATION_MATRIX.md) | experiment |

The top-level claim ("`fizzbuzz N` prints the right lines") is **not proved
end to end**; [ASSURANCE_CASE.md](ASSURANCE_CASE.md) explains exactly which
links are proofs, which are tests, and which are trusted.

## Running everything

Requirements: Linux x86_64, `rustup`, `elan`, Java ≥ 17, `curl`, `unzip`,
`tar`, `python3`, `git`, about 10 GB of disk (Mathlib, toolchains).

```sh
make setup         # pinned tools into .tools/ (versions: scripts/toolchain.env)
make verify        # every required check; writes reports/latest/REPORT.md
```

`make verify` ends with `overall: PASS` only if every check passed. Individual
stages:

| target | what runs |
|---|---|
| `make build` | rustfmt, build with warnings as errors, clippy, no `unsafe` |
| `make test` | unit and CLI tests, Proptest, Quint Connect model-based tests |
| `make prove` | `lake build` (all Lean proofs), axiom audit, Aeneas drift check |
| `make model-check` | Quint typecheck and simulation, Apalache, TLC (safety, liveness, negative control) |
| `make verify-impl` | Verus, Kani |
| `make mutation-test` | injected defects vs every method (about 1 hour) |
| `make mutants-auto` | cargo-mutants vs the test suites |
| `make report` | rebuild the report from recorded results |

Each check is recorded as PASS, FAIL, TIMEOUT, UNSUPPORTED (tool missing) or
SKIPPED, with tool version, property, scope, assumptions and run time.

## Toolchain (pinned)

| tool | version | role |
|---|---|---|
| Lean 4 / Mathlib | v4.36.0 / v4.36.0 | specification and proofs |
| Aeneas (with Charon 0.1.329) | nightly-2026.11.27-0c19cd5 | Rust → Lean translation |
| Verus (Z3 4.16.0) | 0.2026.11.22.1ce6a59 | deductive verification of Rust |
| Kani (CBMC 6.11.0) | 0.68.0 | bit-precise model checking of Rust |
| Quint | v0.35.0 | state machine model, simulation |
| Apalache | v0.63.0 | bounded symbolic model checking |
| TLC (tla2tools) | v1.8.0 | explicit-state model checking |
| quint-connect | 0.1.2 | model-based testing |
| Proptest | 1.9.0 | property-based testing |
| cargo-mutants | v27.1.0 | generated mutants |
| Rust | 1.89.0 (CLI), 1.100.0 (Verus), nightly-2026-11-25 (Charon), nightly-2026-08-21 (Kani) | |

## Repository map

| path | content |
|---|---|
| [SPECIFICATION.md](SPECIFICATION.md) | requirements R1–R5, independent of any implementation |
| [ASSURANCE_CASE.md](ASSURANCE_CASE.md) | claims, evidence, assumptions, gaps, traceability |
| [TRUSTED_COMPUTING_BASE.md](TRUSTED_COMPUTING_BASE.md) | what must be trusted, per method |
| [VERIFICATION_MATRIX.md](VERIFICATION_MATRIX.md) | properties × methods; mutation detection matrix |
| `spec/lean` | mathematical specification and theorems |
| `spec/quint` | state machine model |
| `implementation/rust` | the program |
| `verification/aeneas` | generated Lean model and refinement proofs |
| `verification/verus`, `verification/kani` | Verus driver, Kani harnesses |
| `tests/model_based`, `tests/property_based`, `tests/mutation` | Quint Connect, Proptest, mutants |
| `counterexamples/` | instructive counterexamples |
| `docs/` | [learning path](docs/learning-path.md), [ADRs](docs/adr) |
| `skills/`, [AGENTS.md](AGENTS.md) | procedures for AI agents and contributors |

## License

MIT, see [LICENSE](LICENSE).
