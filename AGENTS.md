# AGENTS.md

Instructions for AI coding agents (and humans) working on this repository.

## What this repository is

One small FizzBuzz implementation (`implementation/rust`) and many
independent arguments that it is correct. The value is in the arguments being
*honest*: every claim in a report must be backed by a check that actually ran,
with its scope and assumptions stated. Read [ASSURANCE_CASE.md](ASSURANCE_CASE.md)
before changing anything.

## Rules (non-negotiable)

1. Never use `sorry`, `admit`, `native_decide`, `axiom`, `assume`-style escape
   hatches, `#[verifier::external_body]`, `#[verifier::exec_allows_no_decreases_clause]`,
   `kani::assume` beyond a documented invariant, or any other way of making a
   verifier accept an unproved claim. `scripts/axiom_audit.sh` must pass.
2. Never weaken a requirement in SPECIFICATION.md, a Lean statement, a Verus
   `ensures`, a Kani assertion, a Quint invariant or a test oracle to make a
   check pass. If the implementation is wrong, fix the implementation.
3. Never exclude code from verification to make a check pass. If a tool
   cannot handle some code, record it in TRUSTED_COMPUTING_BASE.md and
   VERIFICATION_MATRIX.md.
4. Never report a check as passed unless you ran it and it printed its success
   line. Bounded is not unbounded; tested is not proved; model checked is not
   implementation verified. Use the words PASS, FAIL, SKIPPED, UNSUPPORTED,
   TIMEOUT as defined in `scripts/lib.sh`.
5. Keep the implementation simple. `classify` stays about ten lines; no new
   dependencies in `implementation/rust`; no `unsafe`.
6. When something fails, make a minimal reproduction and find the cause before
   changing anything. Do not retry until it passes.
7. Commands in README.md must work. If you change one, run it.

## Layout

| path | content |
|---|---|
| `SPECIFICATION.md` | requirements R1–R5 (implementation-independent) |
| `implementation/rust/src/classify.rs`, `sequence.rs` | the verified core, shared verbatim by Cargo, Verus, Charon/Aeneas, Kani (ADR 0001) |
| `implementation/rust/src/render.rs`, `cli.rs`, `main.rs` | rendering and CLI: tested only |
| `spec/lean/FizzBuzzSpec` | mathematical specification and theorems |
| `verification/aeneas/lean/Fizzbuzz.lean` | **generated**, never edit by hand (ADR 0002) |
| `verification/aeneas/proofs` | refinement proofs: generated model ⊨ specification |
| `verification/verus/main.rs` | Verus driver (includes the shared files) |
| `verification/kani/src/harnesses.rs` | Kani harnesses |
| `spec/quint/fizzbuzz.qnt` | state machine model, invariants, temporal properties |
| `tests/model_based`, `tests/property_based` | Quint Connect and Proptest |
| `tests/mutation` | mutants and the runner that judges every method against them |
| `scripts/` | one script per check; `stage.sh` groups them; `report.py` |

## Commands

```sh
make setup          # pinned tools into .tools/ (see scripts/toolchain.env)
make verify         # every required check, then reports/latest/REPORT.md
make build | test | prove | model-check | verify-impl   # one stage
make mutation-quick # one mutant per detection pattern
make mutation-test  # all mutants, about 30 minutes with 3 jobs; resumable
```

On the maintainer's machine, wrap heavy commands in
`systemd-run --user --scope -q -p MemoryMax=8G -p MemorySwapMax=0 -p CPUQuota=400% -- ...`
(`scripts/lib.sh` does this automatically when systemd user scopes exist).

## Skills

Task procedures that were verified to work are in `skills/`:

- `skills/lean-proofs` — adding or changing Lean theorems; axiom audit
- `skills/rust-verification` — changing the Rust core and keeping Verus, Kani and Aeneas green
- `skills/quint-model-checking` — changing the model; analysing counterexamples
- `skills/verification-reporting` — reporting results, auditing the TCB, adding a new method

## Definition of done for any change

`make verify` ends with `overall: PASS`, `make mutation-test` still detects
every non-equivalent mutant it detected before (or the regression is
explained in VERIFICATION_MATRIX.md), and the documents that describe the
changed behavior are updated to match what now runs.

## Documentation conventions

Explanations live next to the code they explain (file headers, `//!`/`///`,
Lean `/-! -/` and `/-- -/`, Quint `//`). Say why the code exists, what it
guarantees and what it does not, and which check covers it; do not restate
what the code does line by line, and link instead of repeating an
explanation that already exists elsewhere. Never put a line of code that a
mutant in `tests/mutation/mutants.json` matches into a comment: mutants must
match exactly once (`make build` checks this). Changing comments in
`classify.rs` or `sequence.rs` moves source spans in the generated Lean
file: rerun `scripts/aeneas_extract.sh`.
