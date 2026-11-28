# ADR 0005: How mutants are judged, and how the runner survives

Status: accepted (2026-11-28), revised the same day after the first full run
was lost.

## Judging

- Mutants are exact text replacements (`tests/mutation/mutants.json`) that
  must match exactly once, applied to a fresh copy of the repository under
  `target/mutation/work`.
- A method detects a mutant iff it fails (non-zero exit) or exceeds its
  timeout (reported separately as "DETECTED (timeout)"). Exit 3 means "tool
  not installed" and is never a detection. A check killed by a signal the
  runner did not send (in practice: a memory limit) is "inconclusive".
- A BASELINE row (no mutation) runs first; if any method fails on it, the run
  aborts.

## Operating the experiment

A full run executes about 140 checks, some of which take minutes. Each rule
below exists because its absence cost a run.

| rule | what went wrong without it |
|---|---|
| Baseline must pass first | Copies outside the asdf-managed tree could not find `cargo`; every tool exited non-zero in 0.0 s and every mutant looked detected. |
| Each copy has its own Cargo target dir; the seed copied from the baseline excludes `target/kani` | With a shared `CARGO_TARGET_DIR`, Kani verified a previous mutant's artifacts and failed on unmodified code. Cargo's own artifacts are safe to seed: a path dependency's artifact names contain a hash of its path, so a copy never reuses the baseline's `fizzbuzz`. |
| One result = one fsync'ed line in `results.jsonl`; tables rebuilt from it | The first full run wrote its tables only at the end. When it died about 40 minutes in (see the next rows), nothing but raw logs survived. |
| Resume by default, keyed by a hash of the verification-relevant sources, the mutant and the method | Restarting from zero after an interruption repeats every finished check. The key makes reuse safe: editing a verified source or a mutant invalidates exactly the affected results. Markdown and the runner itself are excluded from the hash. |
| Timeouts = max(60 s, 4 × baseline duration), per method | Fixed ceilings (up to 25 minutes per check) made the worst case about 30 hours, longer than the CI job. Factor 4 because Kani took 2× its baseline on one mutant (M05). |
| Every check runs in its own named systemd scope with a memory cap; termination signals the whole scope | One CBMC process reached 16.6 GB; the kernel's OOM killer acted on the cap shared by the whole run, and systemd then stopped the run itself. Separately, after an interrupt that signalled only the process group, a CBMC process was still running when the runner had already exited (why it was outside the reach of the group signal was not established); signalling the cgroup covers every process of the check regardless of process group or session. Without systemd (CI) the runner falls back to process groups. |
| Leader is reaped while waiting for a group to die | A zombie leader still counts as a group member, so every timeout waited the full SIGTERM grace period. |
| Mutants run in parallel (`--jobs`) | Wall-clock time; the baseline still runs alone because it sets the timeouts. |
| `--mode quick` | One mutant per detection pattern observed in the full run, plus the equivalent-mutant control, for a fast sanity check of the machinery. |

## Consequences

- An interrupted or crashed run is resumed with the same command.
- "inconclusive" cells are possible and must be reported as such, not
  folded into detections.
- The experiment needs systemd user scopes for isolation on developer
  machines; CI runners are already isolated per job.
