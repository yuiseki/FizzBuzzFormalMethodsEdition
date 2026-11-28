#!/usr/bin/env bash
# Explicit-state model checking with the pinned TLC (tla2tools.jar).
#   scripts/tlc_check.sh SPEC.qnt MAIN_MODULE (invariant|property) NAME
# The Quint module is translated to TLA+ by `quint compile`; the Apalache
# library modules it EXTENDS (Apalache, Variants) are taken from the pinned
# Apalache distribution. Deadlock checking is ON. Exit 0 iff TLC reports
# "No error has been found". Set TLC_OUT=FILE to keep TLC's full output
# (including any counterexample trace).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/toolchain.env"
spec=$(realpath "$1"); main="$2"; kind="$3"; name="$4"
Q="$ROOT/.tools/bin/quint"; JAR="$ROOT/.tools/bin/tla2tools.jar"
AJAR="$ROOT/.tools/apalache/apalache-${APALACHE_VERSION#v}/lib/apalache.jar"
for f in "$Q" "$JAR" "$AJAR"; do [ -e "$f" ] || { echo "UNSUPPORTED: $f missing (make setup)"; exit 3; }; done
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir -p "$work/lib"
unzip -q -j -o "$AJAR" tla2sany/StandardModules/Apalache.tla tla2sany/StandardModules/Variants.tla -d "$work/lib"
flag=--invariant; [ "$kind" = property ] && flag=--temporal
# quint compile talks to an Apalache server; keep its output dir in $work.
( cd "$work" && "$Q" compile --target tlaplus --main "$main" $flag "$name" \
    --apalache-version "${APALACHE_VERSION#v}" "$spec" > "$main.tla" ) || { echo "FAIL: quint compile"; exit 1; }
tla_name="${main}_fizzbuzz_${name}"
grep -q "^$tla_name ==" "$work/$main.tla" || tla_name="$name"
{ echo "INIT q_init"; echo "NEXT q_step"
  if [ "$kind" = property ]; then echo "PROPERTY $tla_name"; else echo "INVARIANT $tla_name"; fi
} > "$work/$main.cfg"
echo "TLC: $(basename "$JAR") ${TLA_TOOLS_VERSION}; module $main; $kind $tla_name"
java -Xmx2g -XX:+UseParallelGC -DTLA-Library="$work/lib" -cp "$JAR" tlc2.TLC \
  -workers 4 -config "$work/$main.cfg" -metadir "$work/states" "$work/$main.tla" 2>&1 | tee "$work/tlc.out" \
  | grep -E "TLC2 Version|No error|Error:|violated|Deadlock|states generated|depth of the complete|Finished in"
[ -n "${TLC_OUT:-}" ] && cp "$work/tlc.out" "$TLC_OUT"
grep -q "No error has been found" "$work/tlc.out"
