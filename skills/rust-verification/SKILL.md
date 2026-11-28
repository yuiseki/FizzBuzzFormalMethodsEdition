---
name: rust-verification
description: Change the Rust core (classify.rs, sequence.rs) while keeping Verus, Kani and Aeneas+Lean verification green, and analyse their counterexamples. Use for any edit under implementation/rust/src or verification/.
---

# Rust implementation verification

The files `implementation/rust/src/classify.rs` and `sequence.rs` are read
verbatim by Cargo, Verus, Charon/Aeneas and Kani (docs/adr/0001). Keep them
plain Rust; Verus annotations go in `#[cfg_attr(verus_keep_ghost, ...)]`.

## After any change to those two files

Run, in this order, and read the success line of each:

| step | command | success line |
|---|---|---|
| 1 | `scripts/unit.sh && scripts/proptest.sh` | `test result: ok` for every suite |
| 2 | `scripts/verus.sh` | `verification results:: N verified, 0 errors` |
| 3 | `scripts/kani.sh` (or `scripts/kani.sh HARNESS`) | `Complete - 8 successfully verified harnesses, 0 failures` |
| 4 | `scripts/aeneas_extract.sh` then `scripts/lean_build.sh` | `Build completed successfully` |
| 5 | `scripts/aeneas_extract.sh --check` | `PASS: committed Fizzbuzz.lean is identical` |
| 6 | `scripts/mbt.sh` | `test result: ok. 1 passed` |

Step 4 regenerates the Lean model; the refinement proofs may then need
updating (see `skills/lean-proofs`). Moving lines changes source spans in the
generated comments, so step 5 fails until you regenerate.

## Reading failures

- Verus `postcondition not satisfied`: the code or the `ensures` is wrong.
  Check the requirement before touching the `ensures`; never weaken it.
- Verus asks for `old`/`final` on `self`: use `final(self)` for the post-state.
- Kani `Failed Checks: ...`: get a concrete failing input with
  `scripts/kani.sh harnesses::NAME -Z concrete-playback --concrete-playback=print`;
  it prints a unit test whose `concrete_vals` hold the input bytes, each
  preceded by a comment with the decoded value (e.g. `// 18446744073709551615ul`). `unwinding
  assertion` failures mean the bound is too small or the loop does not
  terminate; raise the bound only if the loop provably terminates.
- Lean `omega could not prove the goal` after regeneration: the generated code
  changed shape. Compare the old and new `Fizzbuzz.lean`; if the behavior is
  the same, adapt the proof; if not, the implementation broke a requirement.
- `No version is set for command cargo`: the asdf shim cannot see a
  `.tool-versions`; set `ASDF_RUST_VERSION=stable` or work inside the repo tree.

## Scope reminders

Verus and Aeneas do not look at `render.rs`, `cli.rs`, `main.rs`; Kani covers
`render` only for numbers below 1000. Those parts are tested, not verified.
