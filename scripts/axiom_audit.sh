#!/usr/bin/env bash
# Audit the axioms used by the main Lean theorems.
# PASS iff every theorem uses only propext, Classical.choice, Quot.sound,
# and no `sorry` (sorryAx) appears anywhere in the Lean sources.
set -euo pipefail
cd "$(dirname "$0")/.."
out=reports/latest/axiom_audit.txt
mkdir -p "$(dirname "$out")"
lake env lean scripts/lean/AxiomAudit.lean > "$out" 2>&1 || { cat "$out"; echo "FAIL: audit file did not elaborate"; exit 1; }
cat "$out"
expected=$(grep -c '^#print axioms' scripts/lean/AxiomAudit.lean)
got=$(grep -c "depends on axioms\|does not depend on any axioms" "$out" || true)
if [ "$got" -ne "$expected" ]; then echo "FAIL: expected $expected axiom reports, got $got"; exit 1; fi
bad=$(grep -o "depends on axioms: \[.*\]" "$out" | sed 's/.*\[//; s/\]//' | tr ',' '\n' | sed 's/ //g' \
      | grep -v -x -e propext -e Classical.choice -e Quot.sound || true)
if [ -n "$bad" ]; then echo "FAIL: unapproved axioms: $bad"; exit 1; fi
# Comments may mention these words; code may not (see scripts/lean/forbidden_tokens.py).
if ! python3 scripts/lean/forbidden_tokens.py spec verification/aeneas/proofs scripts/lean; then
  echo "FAIL: sorry/admit/native_decide/axiom found in Lean code"; exit 1
fi
echo "PASS: $expected theorems use only propext, Classical.choice, Quot.sound"
