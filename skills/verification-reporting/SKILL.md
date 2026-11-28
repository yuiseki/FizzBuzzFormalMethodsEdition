---
name: verification-reporting
description: Report verification results honestly, audit axioms and the trusted computing base, and add a new verification method to the pipeline. Use before claiming any result, when writing reports, or when integrating a new tool.
---

# Verification reporting and adding methods

## Reporting

1. `make verify` (or one stage) writes `reports/latest/results.tsv`;
   `scripts/report.py` writes `REPORT.md` and `results.json`.
2. Quote statuses exactly as recorded. Overall PASS requires every row PASS
   and every stage present.
3. For each claim, give: tool and version, property, scope (unbounded /
   exhaustive up to N / bounded k steps / random n samples), assumptions.
4. Never merge levels: a Lean theorem about the Aeneas model is not a theorem
   about the binary; a TLC result about the model is not about the Rust code;
   Proptest is not a proof.

## Auditing axioms and the TCB

- `scripts/axiom_audit.sh`: only `propext`, `Classical.choice`, `Quot.sound`.
- `grep -rn "kani::assume\|external_body\|assume(" implementation verification`
  and justify each hit in TRUSTED_COMPUTING_BASE.md.
- When a tool version changes, update `scripts/toolchain.env`, TCB tables and
  rerun everything, including `make mutation-test`.

## Adding a new verification method

1. Minimal proof of concept on the existing shared source first; record what
   the tool cannot handle.
2. A script `scripts/<tool>.sh` that exits 0 only on an explicit success
   line, 3 if the tool is missing, non-zero otherwise.
3. A `c ...` line in the right stage of `scripts/stage.sh` with honest
   property, scope and assumptions.
4. Pinned version in `scripts/toolchain.env`; install step in `scripts/setup.sh`.
5. A column in `tests/mutation/run.py`, then run `make mutation-test` and
   document what it detects and misses in VERIFICATION_MATRIX.md.
6. TCB entry, ASSURANCE_CASE.md trace entry, README table row.

Success: the new method passes on the baseline and detects at least one
mutant that is in its scope; if it detects nothing, report that.
