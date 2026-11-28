# ADR 0005: How mutants are judged

Status: accepted (2026-11-28)

## Decision

- Mutants are exact text replacements (`tests/mutation/mutants.json`) that
  must match exactly once, applied to a fresh copy of the repository under
  `target/mutation/work`.
- Every method runs on the copy; a method detects a mutant iff it fails
  (non-zero exit or timeout). Exit 3 means "tool not installed" and is never
  counted as a detection.
- A BASELINE row (no mutation) runs first; if any method fails on it, the run
  aborts.
- Each copy has its own Cargo target directory.

## Why the last two rules exist

Both were learned the hard way on 2026-11-28:

1. Without the baseline, a copy outside the asdf-managed directory tree
   could not find `cargo`, every tool exited non-zero in 0.0 s, and every
   mutant looked "detected".
2. With a shared `CARGO_TARGET_DIR`, Kani picked up artifacts of the
   previous mutant and reported failures on the unmodified code. The baseline
   caught it.
