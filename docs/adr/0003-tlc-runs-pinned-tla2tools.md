# ADR 0003: TLC runs the pinned tla2tools.jar on `quint compile` output

Status: accepted (2026-11-28)

## Context

`quint verify --backend tlc` works, but runs the TLC classes bundled inside
the Apalache jar of Quint's default Apalache version (0.62.4 for Quint
0.35.0), not an independently pinned TLC.

## Decision

`scripts/tlc_check.sh` translates the Quint module with
`quint compile --target tlaplus` (with the invariant or temporal property
to keep), adds `Apalache.tla` and `Variants.tla` from the pinned Apalache
0.63.0 distribution to TLC's library path, and runs
`java -cp tla2tools.jar tlc2.TLC` from the pinned TLA+ tools v1.8.0, with
deadlock checking on.

## Consequences

TLC and Apalache are separate tool chains apart from the shared Quint
front end and translation. The translation (`quint compile`) is trusted.

## Liveness is checked with TLC only

`quint verify --temporal ...` with the Apalache backend stops with "Apalache
has experimental support for temporal properties and might give incorrect
results. Consider using --backend tlc" (Quint v0.35.0, Apalache 0.63.0,
2026-11-28). Apalache is therefore used for safety invariants only, and all
temporal properties (termination, every number output, the no-fairness
negative control) are checked by TLC.
