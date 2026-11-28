#!/usr/bin/env python3
"""Mutation testing of the verification machinery itself.

For every mutant in mutants.json, apply it to a fresh copy of the repository
and run each verification method on the copy. A method DETECTS a mutant when
it fails (non-zero exit or timeout); it MISSES the mutant when it passes.

Usage:
  tests/mutation/run.py [--only M01,Q03] [--skip-impl] [--skip-model]

Results: reports/latest/mutation/matrix.tsv, matrix.md and one log per run.
The copy lives under target/mutation/work and shares read-only inputs with
the original repository (symlinks to .tools and .lake/packages); each copy has
its own Cargo target directory. A BASELINE row (no mutation) runs first: if any method
fails on the unmodified copy, the run aborts, because a failure would then
say nothing about the mutants.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "reports" / "latest" / "mutation"
LOGS = OUT / "logs"
WORK = ROOT / "target" / "mutation" / "work"
BASELINE = {"id": "BASE", "name": "BASELINE (no mutation; every method must pass)",
            "file": "-", "old": None, "new": None}

# Timeouts. The numbers in the tables below are ceilings used only for the
# BASELINE row. After the baseline, each method's timeout becomes
#   max(TIMEOUT_FLOOR, TIMEOUT_FACTOR x its baseline duration),
# because a fixed generous ceiling made the worst case about 30 hours
# (every method of every mutant hitting its ceiling), longer than the CI job.
# A mutant that makes a check run past its limit (e.g. non-termination) is
# reported as "DETECTED (timeout)", never as a plain detection.
TIMEOUT_FACTOR = 4
TIMEOUT_FLOOR = 60
LIMITS = {}  # method -> seconds, filled from the baseline


def limit_for(method, ceiling):
    return LIMITS.get(method, ceiling)


def learn_limit(method, secs):
    LIMITS[method] = max(TIMEOUT_FLOOR, int(TIMEOUT_FACTOR * secs) + 1)


# (column, command relative to the copy, ceiling timeout in seconds)
IMPL_METHODS = [
    ("unit+cli tests", ["scripts/unit.sh"], 300),
    ("proptest", ["scripts/proptest.sh"], 600),
    ("quint-connect MBT", ["scripts/mbt.sh"], 600),
    ("kani", ["scripts/kani.sh"], 1200),
    ("verus", ["scripts/verus.sh"], 600),
    ("aeneas+lean", None, 1500),  # special: extract then build proofs
]

INVARIANTS = ["correctClassification", "noDuplicates", "ascendingOrder", "inRange",
              "outputImmutable", "completeOnDone", "noTransitionAfterDone",
              "progressConsistent"]


def log_path(mid, method):
    safe = method.replace(" ", "_").replace("+", "_").replace("/", "_")
    return LOGS / f"{mid}__{safe}.log"


def run(cmd, cwd, timeout, log, env=None):
    """Run a command; return (status, seconds). status: PASS/FAIL/TIMEOUT/UNSUPPORTED."""
    start = time.time()
    with open(log, "w") as fh:
        fh.write(f"$ {' '.join(cmd)}\n")
        fh.flush()
        try:
            p = subprocess.run(cmd, cwd=cwd, stdout=fh, stderr=subprocess.STDOUT,
                               timeout=timeout, env=env, start_new_session=True)
            code = p.returncode
        except subprocess.TimeoutExpired:
            fh.write(f"\nTIMEOUT after {timeout}s\n")
            return "TIMEOUT", time.time() - start
    secs = time.time() - start
    if code == 0:
        return "PASS", secs
    if code == 3:
        return "UNSUPPORTED", secs
    return "FAIL", secs


def verdict(status):
    return {"PASS": "missed", "FAIL": "DETECTED", "TIMEOUT": "DETECTED (timeout)",
            "UNSUPPORTED": "unsupported"}[status]


def make_copy(tmp):
    files = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                           cwd=ROOT, check=True, capture_output=True).stdout.split(b"\0")
    for f in files:
        if not f:
            continue
        src = ROOT / f.decode()
        if not src.is_file():
            continue
        dst = tmp / f.decode()
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
    os.symlink(ROOT / ".tools", tmp / ".tools")
    (tmp / ".lake").mkdir()
    os.symlink(ROOT / ".lake" / "packages", tmp / ".lake" / "packages")
    if (ROOT / ".lake" / "build").exists():
        shutil.copytree(ROOT / ".lake" / "build", tmp / ".lake" / "build", symlinks=True)


def apply(path, old, new):
    text = path.read_text()
    n = text.count(old)
    if n != 1:
        raise SystemExit(f"mutant does not apply exactly once ({n} matches) in {path}")
    path.write_text(text.replace(old, new))


def env_for_copy():
    # Each copy builds into its own target/ directory. A shared CARGO_TARGET_DIR
    # let Kani pick up stale artifacts of a previous mutant (caught by the
    # baseline check), so builds are never shared between mutants.
    env = dict(os.environ)
    env.pop("CARGO_TARGET_DIR", None)
    env.setdefault("RUSTUP_HOME", subprocess.run(["rustup", "show", "home"], capture_output=True,
                                                 text=True).stdout.strip())
    return env


def impl_mutant(m):
    row = {"id": m["id"], "name": m["name"], "file": m["file"]}
    WORK.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=f"{m['id']}-", dir=WORK) as t:
        tmp = Path(t)
        make_copy(tmp)
        if m.get("old") is not None:
            apply(tmp / m["file"], m["old"], m["new"])
        env = env_for_copy()
        for method, cmd, ceiling in IMPL_METHODS:
            timeout = limit_for(method, ceiling)
            log = log_path(m["id"], method)
            if cmd is not None:
                status, secs = run(cmd, tmp, timeout, log, env)
                row[method] = verdict(status)
            else:
                status, secs = run(["scripts/aeneas_extract.sh"], tmp, min(300, timeout), log, env)
                if status != "PASS":
                    row[method] = "not translated" if status == "FAIL" else verdict(status)
                else:
                    log2 = log_path(m["id"], method + " lean")
                    status, secs2 = run(["scripts/lean_build.sh", "FizzBuzzRefinement"], tmp,
                                        timeout, log2, env)
                    secs += secs2
                    row[method] = verdict(status)
            if m["id"] == "BASE":
                learn_limit(method, secs)
            print(f"  {m['id']} {method:20s} {row[method]:20s} {secs:7.1f}s", flush=True)
    return row


def model_mutant(m):
    row = {"id": m["id"], "name": m["name"], "file": m.get("file", "spec/quint/fizzbuzz.qnt")}
    WORK.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=f"{m['id']}-", dir=WORK) as t:
        tmp = Path(t)
        spec = tmp / "fizzbuzz.qnt"
        shutil.copy2(ROOT / "spec" / "quint" / "fizzbuzz.qnt", spec)
        if m.get("old") is not None:
            apply(spec, m["old"], m["new"])
        quint = str(ROOT / ".tools" / "bin" / "quint")
        apv = (ROOT / "scripts" / "toolchain.env").read_text().split("APALACHE_VERSION=v")[1].split()[0]
        checks = [
            ("quint typecheck", [quint, "typecheck", str(spec)], 120),
            ("quint simulation", [quint, "run", "--main", "fizzbuzz_15", "--invariant", "safety",
                                  "--max-steps", "40", "--max-samples", "500", str(spec)], 300),
            ("apalache (bounded, 33 steps)", [quint, "verify", "--main", "fizzbuzz_15",
                                              "--invariants", *INVARIANTS, "--max-steps", "33",
                                              "--apalache-version", apv, str(spec)], 900),
            ("tlc safety", [str(ROOT / "scripts" / "tlc_check.sh"), str(spec), "fizzbuzz_15",
                            "invariant", "safety"], 600),
            ("tlc termination", [str(ROOT / "scripts" / "tlc_check.sh"), str(spec), "fizzbuzz_15",
                                 "property", "termination"], 600),
            ("tlc every number output", [str(ROOT / "scripts" / "tlc_check.sh"), str(spec),
                                         "fizzbuzz_15", "property", "everyNumberOutput"], 600),
        ]
        for method, cmd, ceiling in checks:
            timeout = limit_for(method, ceiling)
            log = log_path(m["id"], method)
            status, secs = run(cmd, tmp, timeout, log)
            if m["id"] == "BASE":
                learn_limit(method, secs)
            row[method] = verdict(status)
            text = log.read_text(errors="replace")
            if method.startswith("apalache") and status == "FAIL":
                hits = sorted({line.split("❌", 1)[1].strip() for line in text.splitlines()
                               if "❌" in line})
                if hits:
                    row[method] += ": " + ", ".join(hits)
                cex = sorted(tmp.glob("_apalache-out/**/violation*.itf.json"))
                if cex:
                    (OUT / "counterexamples").mkdir(parents=True, exist_ok=True)
                    shutil.copy2(cex[0], OUT / "counterexamples" / f"{m['id']}.itf.json")
            if method.startswith("tlc") and "Deadlock reached" in text:
                row[method] += " (deadlock)"
            if method.startswith("tlc") and "Temporal properties were violated" in text:
                row[method] += " (liveness)"
            print(f"  {m['id']} {method:30s} {row[method]:30s} {secs:7.1f}s", flush=True)
    return row


def write_tables(rows, columns, name):
    OUT.mkdir(parents=True, exist_ok=True)
    tsv = OUT / f"{name}.tsv"
    with open(tsv, "w") as fh:
        fh.write("\t".join(["id", "mutant", "file"] + columns) + "\n")
        for r in rows:
            fh.write("\t".join([r["id"], r["name"], r["file"]] + [r.get(c, "-") for c in columns]) + "\n")
    md = OUT / f"{name}.md"
    with open(md, "w") as fh:
        fh.write("| id | mutant | " + " | ".join(columns) + " |\n")
        fh.write("|---|---|" + "---|" * len(columns) + "\n")
        for r in rows:
            fh.write(f"| {r['id']} | {r['name']} | " + " | ".join(r.get(c, "-") for c in columns) + " |\n")
    print(f"wrote {tsv} and {md}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--skip-impl", action="store_true")
    ap.add_argument("--skip-model", action="store_true")
    a = ap.parse_args()
    only = set(filter(None, a.only.split(",")))
    spec = json.loads((Path(__file__).parent / "mutants.json").read_text())
    LOGS.mkdir(parents=True, exist_ok=True)
    if not a.skip_impl:
        print("[BASE] baseline", flush=True)
        base = impl_mutant(dict(BASELINE))
        rows = [base]
        if any(base[c] != "missed" for c, _, _ in IMPL_METHODS):
            write_tables(rows, [c for c, _, _ in IMPL_METHODS], "implementation_matrix")
            raise SystemExit("baseline failed: fix the environment before judging mutants")
        print("  timeouts from baseline: " + ", ".join(f"{k} {v}s" for k, v in LIMITS.items()), flush=True)
        (OUT / "timeouts.txt").write_text("".join(f"{k}\t{v}\n" for k, v in LIMITS.items()))
        for m in spec["implementation"]:
            if only and m["id"] not in only:
                continue
            print(f"[{m['id']}] {m['name']}", flush=True)
            rows.append(impl_mutant(m))
        write_tables(rows, [c for c, _, _ in IMPL_METHODS], "implementation_matrix")
    if not a.skip_model:
        cols = ["quint typecheck", "quint simulation", "apalache (bounded, 33 steps)",
                "tlc safety", "tlc termination", "tlc every number output"]
        print("[BASE] baseline", flush=True)
        base = model_mutant(dict(BASELINE, file="spec/quint/fizzbuzz.qnt"))
        rows = [base]
        if any(base[c] != "missed" for c in cols):
            write_tables(rows, cols, "model_matrix")
            raise SystemExit("baseline failed: fix the environment before judging mutants")
        print("  timeouts from baseline: " + ", ".join(f"{k} {v}s" for k in cols for v in [LIMITS[k]]), flush=True)
        with open(OUT / "timeouts.txt", "a") as fh:
            fh.write("".join(f"{k}\t{LIMITS[k]}\n" for k in cols))
        for m in spec["model"]:
            if only and m["id"] not in only:
                continue
            print(f"[{m['id']}] {m['name']}", flush=True)
            rows.append(model_mutant(m))
        write_tables(rows, cols, "model_matrix")


if __name__ == "__main__":
    sys.exit(main())
