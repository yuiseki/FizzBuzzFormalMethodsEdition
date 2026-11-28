# Verification scripts: keeping assurance, not just obtaining it

Running a prover once shows that a proof existed on one machine on one day.
These scripts exist so that the same claims can be re-established by anyone,
on every commit, and so that a failure can never be mistaken for a success.
Each script header says which claim it checks; this page explains the
practices they share.

## The pipeline

```mermaid
flowchart LR
  setup[setup.sh<br/>pinned tools] --> stage
  subgraph stage[stage.sh: one stage per CI job]
    build[build] --- test[test] --- prove[prove] --- mc[model-check] --- impl[verify-impl]
  end
  stage -->|each check via run_check| tsv[(reports/latest/results.tsv)]
  tsv --> report[report.py] --> md[REPORT.md + results.json<br/>overall PASS / NOT PASS]
```

| script | role |
|---|---|
| `toolchain.env` | every tool version, in one place |
| `setup.sh` | installs exactly those versions into `.tools/` (and Quint's cache) |
| `lib.sh` | `run_check`: runs one check, derives its status, records it |
| `stage.sh` | the list of checks per stage, with property, scope and assumptions |
| `unit.sh`, `proptest.sh`, `mbt.sh` | tests |
| `lean_build.sh`, `axiom_audit.sh`, `aeneas_extract.sh` | proofs |
| `tlc_check.sh` (+ Quint/Apalache commands in `stage.sh`) | model checking |
| `verus.sh`, `kani.sh` | implementation verification |
| `cargo_mutants.sh` | generated mutants for the test suites |
| `report.py` | aggregation and the overall verdict |

## Practices, and why each exists

**Pinned toolchains** (`toolchain.env`). Verifiers change what they accept:
between releases Verus changed the syntax for the post-state of `&mut self`
(`final(self)`), and each verifier requires its own Rust compiler version.
An unpinned tool makes yesterday's PASS unreproducible today. Pinning also
covers downloads tools make on their own: Quint fetches its simulator and
Apalache from GitHub at run time, and one CI run failed with
`Failed to fetch from GitHub: Forbidden` (rate limit) until `setup.sh`
pre-placed them.

**Statuses come from exit codes, never from hope** (`lib.sh`). `0` is PASS,
`3` is UNSUPPORTED (tool missing), `124` is TIMEOUT, anything else FAIL; a
script exits 0 only after seeing the tool's explicit success line (for
example Verus' `N verified, 0 errors`). A missing tool is therefore never
reported as a pass, and `report.py` says NOT PASS if any check is not PASS
or any stage did not run at all.

**Scope and assumptions are recorded with the result** (`stage.sh`). "TLC
PASS" means nothing without "all reachable states, N ≤ 30"; "Kani PASS"
means something different for a loop-free harness than for one with unwind
bound 8. The recorded strings are what the report prints.

**The commit is recorded** (`report.py`). A result is about a specific
source tree; the report includes the commit and whether the working tree
had uncommitted changes.

**Axiom audit** (`axiom_audit.sh`). Lean accepts `sorry` with only a warning
and accepts any declared `axiom`. A build that succeeds is therefore not yet
evidence. The audit prints `#print axioms` for each main theorem and fails
on anything beyond Lean's three standard axioms, and greps the sources for
`sorry`, `admit` and `axiom`.

**Drift check** (`aeneas_extract.sh --check`). The Lean model of the Rust
code is generated and committed. If someone edits the Rust code and not the
model, the proofs would still pass, about code that no longer exists. The
check regenerates the model and fails on any difference.

**Negative control** (`mc.tlc.no_fairness_control` in `stage.sh`). A check
that cannot fail proves nothing. TLC is run on a property that *must* be
violated (termination without fairness); if it ever passes, the pipeline is
broken (wrong property name, wrong module, TLC not running) and the stage
fails. The mutation runner's baseline row plays the same role for
`tests/mutation`.

**Failures are kept, not retried away.** Every check writes a log under
`reports/latest/logs/`; CI uploads them. A flaky check is a bug to fix (one
Proptest property was rewritten after it exceeded Proptest's reject limit),
not a reason to rerun.

**Resource limits.** On machines with systemd user scopes, `lib.sh` runs
each check with a memory and CPU cap so that a runaway solver cannot take
down the machine.

## Where the trusted boundary is drawn

The scripts themselves are trusted to report correctly; the mitigations
above are why that trust is reasonable. Everything else that is trusted is
listed in [TRUSTED_COMPUTING_BASE.md](../TRUSTED_COMPUTING_BASE.md).
