#!/usr/bin/env python3
"""Mutation testing of the verification machinery itself.

For every mutant in mutants.json, apply it to a fresh copy of the repository
and run each verification method on the copy. A method DETECTS a mutant when
it fails (non-zero exit or timeout); it MISSES the mutant when it passes.
See tests/mutation/README.md for what the results mean.

Usage:
  tests/mutation/run.py [--mode quick|full] [--jobs N] [--only M01,Q03]
                        [--skip-impl] [--skip-model] [--fresh] [--no-cache]

Operational properties (each one exists because its absence hurt):

* Every single result (one mutant x one method) is appended to
  reports/latest/mutation/results.jsonl and fsync'ed as soon as it is known.
  Tables are regenerated from that file after every mutant.
* The run verifies the commit checked out at start (HEAD): copies are made
  with `git archive`, so the working tree can be edited during a run.
  Uncommitted changes are not verified; the runner says so.
* Resuming is the default: a result is reused iff its key matches, where the
  key hashes the verification-relevant sources of that commit (implementation/, spec/,
  verification/, tests/, scripts/, build manifests), the mutant definition
  and the method. Editing any of those invalidates the old results instead of
  silently reusing them. --fresh discards everything.
* A BASELINE row (no mutation) runs first, alone. If any method fails on the
  unmodified copy, the run aborts: a failure would then say nothing about
  mutants. (Without this guard, an environment problem once made every
  mutant look "detected" in 0.0 s.)
* Timeouts come from the baseline: max(TIMEOUT_FLOOR, TIMEOUT_FACTOR x the
  baseline duration of that method). Fixed generous ceilings made the worst
  case about 30 hours. A check stopped by its timeout is reported as
  "DETECTED (timeout)", never as a plain detection.
* Every command runs in its own process group; on timeout or Ctrl-C the
  whole group is terminated (SIGTERM, then SIGKILL), so solver and JVM
  children cannot outlive their check.
* Every command gets its own memory cap (a systemd user scope, MemoryMax
  from --memory, when available). Once a single CBMC process of one Kani
  check grew to 16.6 GB, the cap shared by the whole run was hit, and the
  kernel's OOM kill of that check took the entire run down with it. A
  command killed by SIGKILL that the runner did not send is recorded as
  KILLED ("inconclusive"), not as a detection: running out of memory says
  nothing about the mutant.
* Mutants run in parallel (--jobs), each in its own copy under
  target/mutation/work with its own Cargo target directory.
* Build cache: each copy's target/ is seeded from the baseline copy's,
  EXCEPT target/kani. A shared target directory once let Kani verify a
  previous mutant's artifacts; Cargo itself is safe here because a path
  dependency's artifact names include a hash of its path. --no-cache
  disables seeding.
"""
import argparse
import hashlib
import json
import os
import shutil
import signal
import subprocess
import sys
import re
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "reports" / "latest" / "mutation"
LOGS = OUT / "logs"
STATE = OUT / "results.jsonl"
WORK = ROOT / "target" / "mutation" / "work"
SEED = ROOT / "target" / "mutation" / "seed-target"
BASELINE = {"id": "BASE", "name": "BASELINE (no mutation; every method must pass)",
            "file": "-", "old": None, "new": None}

TIMEOUT_FACTOR = 4
TIMEOUT_FLOOR = 60

# Quick mode: one mutant per detection pattern seen in the full experiment,
# plus the equivalent-mutant control.
QUICK = {"M02", "M05", "M06", "M10", "M11", "E01", "Q01", "Q04", "Q08"}

# (column, command relative to the copy, ceiling timeout for the baseline)
IMPL_METHODS = [
    ("unit+cli tests", ["scripts/unit.sh"], 300),
    ("proptest", ["scripts/proptest.sh"], 600),
    ("quint-connect MBT", ["scripts/mbt.sh"], 600),
    ("kani", ["scripts/kani.sh"], 1200),
    ("verus", ["scripts/verus.sh"], 600),
    ("aeneas+lean", None, 1500),  # special: extract, then check the proofs
]
MODEL_COLUMNS = ["quint typecheck", "quint simulation", "apalache (bounded, 33 steps)",
                 "tlc safety", "tlc termination", "tlc every number output",
                 "quint-connect MBT (vs correct Rust)"]
INVARIANTS = ["correctClassification", "noDuplicates", "ascendingOrder", "inRange",
              "outputImmutable", "completeOnDone", "noTransitionAfterDone",
              "progressConsistent"]
RELEVANT = ["implementation", "spec", "verification", "tests", "scripts", "Cargo.toml",
            "Cargo.lock", "lakefile.toml", "lake-manifest.json", "lean-toolchain",
            "rust-toolchain.toml"]

# A failing exit code is not yet a detection: the tool may have crashed or
# failed to start. A failure counts as a detection only if the log contains
# the tool's own report of a violated property (strings observed in real
# runs). Otherwise it is recorded as ERROR ("inconclusive"). Without this
# rule, two Apalache servers racing for port 8822 once produced a false
# "detection" of a mutant that no invariant can see.
EVIDENCE = {
    "unit+cli tests": r"test result: FAILED",
    "proptest": r"test result: FAILED",
    "quint-connect MBT": r"test result: FAILED",
    "kani": r"VERIFICATION:- FAILED",
    "verus": r"verification results:: \d+ verified, [1-9]\d* errors",
    "aeneas+lean": r"error: \S+\.lean:\d+:\d+:",
    "quint typecheck": r"error",
    "quint simulation": r"\[violation\]",
    "apalache (bounded, 33 steps)": r"\[violation\]",
    "tlc safety": r"is violated|Deadlock reached",
    "tlc termination": r"were violated|was violated|Deadlock reached",
    "tlc every number output": r"were violated|was violated|Deadlock reached",
    "quint-connect MBT (vs correct Rust)": r"test result: FAILED",
}

LOCK = threading.Lock()
# Quint starts an Apalache server on a fixed port (8822) for `quint verify`
# and `quint compile`; concurrent servers fail with "Address already in use".
APALACHE = threading.Lock()
ACTIVE = set()  # (process group id, systemd scope or None) of running commands
STOP = threading.Event()


# ------------------------------------------------------------------ state

COMMIT = None  # the commit under test; copies are made from it, not from the working tree


def source_fingerprint(commit):
    """Hash of the verification-relevant files of `commit` (blob ids)."""
    out = subprocess.run(["git", "ls-tree", "-r", commit, "--", *RELEVANT], cwd=ROOT, check=True,
                         capture_output=True, text=True).stdout
    h = hashlib.sha256()
    for line in sorted(out.splitlines()):
        meta, name = line.split("\t", 1)
        # The runner itself and Markdown cannot change what a verifier decides.
        # mutants.json is excluded too: each result key already contains its
        # own mutant's definition.
        if name in ("tests/mutation/run.py", "tests/mutation/mutants.json") or name.endswith(".md"):
            continue
        h.update((name + " " + meta.split()[2] + "\n").encode())
    return h.hexdigest()


def result_key(fp, mutant, method):
    m = {k: mutant.get(k) for k in ("id", "file", "old", "new")}
    return hashlib.sha256(json.dumps([fp, m, method], sort_keys=True).encode()).hexdigest()[:24]


def load_state(fresh):
    if fresh and STATE.exists():
        STATE.unlink()
    done = {}
    if STATE.exists():
        for line in STATE.read_text().splitlines():
            try:
                rec = json.loads(line)
            except json.JSONDecodeError:
                continue  # a torn last line from an interrupted write
            done[rec["key"]] = rec
    return done


def persist(rec):
    with LOCK:
        STATE.parent.mkdir(parents=True, exist_ok=True)
        with open(STATE, "a") as fh:
            fh.write(json.dumps(rec, sort_keys=True) + "\n")
            fh.flush()
            os.fsync(fh.fileno())


# --------------------------------------------------------------- running

def kill_group(pgid, proc=None):
    """SIGTERM the process group, then SIGKILL whatever is left after 10 s."""
    for sig, wait in ((signal.SIGTERM, 10), (signal.SIGKILL, 0)):
        try:
            os.killpg(pgid, sig)
        except ProcessLookupError:
            return
        deadline = time.time() + wait
        while time.time() < deadline:
            if proc is not None:
                proc.poll()  # reap the leader: a zombie still counts as a group member
            try:
                os.killpg(pgid, 0)
            except ProcessLookupError:
                return
            time.sleep(0.2)


MEMORY = "8G"


SCOPES_OK = None
COUNTER = iter(range(10**9))


def scopes_available():
    global SCOPES_OK
    if SCOPES_OK is None:
        SCOPES_OK = (not os.environ.get("CI") and shutil.which("systemd-run") is not None and
                     subprocess.run(["systemctl", "--user", "is-system-running"],
                                    capture_output=True).returncode in (0, 1))  # 1 = degraded
    return SCOPES_OK


def capped(cmd):
    """Wrap a command in its own named, memory-capped systemd scope when possible.
    Returns (command, unit name or None)."""
    if not scopes_available():
        return cmd, None
    with LOCK:
        unit = f"fbfme-mutation-{os.getpid()}-{next(COUNTER)}.scope"
    return ["systemd-run", "--user", "--scope", "-q", f"--unit={unit}",
            "-p", f"MemoryMax={MEMORY}", "-p", "MemorySwapMax=0", "-p", "OOMPolicy=stop",
            "--", *cmd], unit


def kill_unit(unit):
    """Signal every process in the scope's cgroup: unlike a process group,
    a cgroup cannot be left by changing process group or session (once a CBMC process was still running after its group had been signalled)."""
    if unit is None:
        return
    for sig, wait in (("SIGTERM", 10), ("SIGKILL", 0)):
        subprocess.run(["systemctl", "--user", "kill", "-s", sig, unit], capture_output=True)
        deadline = time.time() + wait
        while time.time() < deadline:
            if subprocess.run(["systemctl", "--user", "is-active", "-q", unit]).returncode != 0:
                return
            time.sleep(0.2)


def run(cmd, cwd, timeout, log, env=None):
    """Run a command in its own process group (and memory scope).
    Returns (status, seconds); status is PASS, FAIL, TIMEOUT, KILLED or UNSUPPORTED."""
    if STOP.is_set():
        raise KeyboardInterrupt
    start = time.time()
    with open(log, "w") as fh:
        fh.write(f"$ {' '.join(cmd)}\n# timeout {timeout}s\n")
        fh.flush()
        full, unit = capped(cmd)
        p = subprocess.Popen(full, cwd=cwd, stdout=fh, stderr=subprocess.STDOUT,
                             env=env, start_new_session=True)
        with LOCK:
            ACTIVE.add((p.pid, unit))
        try:
            code = p.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            kill_unit(unit)
            kill_group(p.pid, p)
            p.wait()
            fh.write(f"\nTIMEOUT after {timeout}s (all processes of the check terminated)\n")
            return "TIMEOUT", time.time() - start
        finally:
            kill_unit(unit)  # stragglers that outlived the leader
            kill_group(p.pid, p)
            with LOCK:
                ACTIVE.discard((p.pid, unit))
    if STOP.is_set():
        raise KeyboardInterrupt
    secs = time.time() - start
    # With OOMPolicy=stop an OOM kill inside the scope makes systemd stop the
    # whole scope, so the leader usually dies of SIGTERM, not SIGKILL.
    killed = (-signal.SIGKILL, 128 + signal.SIGKILL, -signal.SIGTERM, 128 + signal.SIGTERM)
    if code in killed:
        with open(log, "a") as fh:
            fh.write(f"\nKILLED (exit {code}) by a signal the runner did not send (memory limit?)\n")
        return "KILLED", secs
    return ("PASS" if code == 0 else "UNSUPPORTED" if code == 3 else "FAIL"), secs


# Methods that *run* code. For them, exceeding the time limit means the code
# did not terminate, which is a detection. For model checkers and provers a
# timeout only means the tool did not finish: inconclusive. (Mutant Q08 once
# made Apalache slower than its limit and was reported as "detected".)
EXECUTES = {"unit+cli tests", "proptest", "quint-connect MBT", "quint-connect MBT (vs correct Rust)"}


def verdict(status, method=None):
    if status == "TIMEOUT" and method is not None and method not in EXECUTES:
        return "inconclusive (timeout)"
    return {"PASS": "missed", "FAIL": "DETECTED", "TIMEOUT": "DETECTED (timeout)",
            "KILLED": "inconclusive (killed: resource limit)",
            "ERROR": "inconclusive (tool error, see log)",
            "UNSUPPORTED": "unsupported"}[status]


def log_path(mid, method):
    safe = method.replace(" ", "_").replace("+", "_").replace("/", "_").replace(",", "")
    return LOGS / f"{mid}__{safe}.log"


def make_copy(tmp, use_cache):
    # Copies come from the commit recorded at start, so editing the working
    # tree while a run is in progress cannot change what is being verified.
    archive = subprocess.run(["git", "archive", "--format=tar", COMMIT], cwd=ROOT, check=True,
                             capture_output=True).stdout
    subprocess.run(["tar", "-x", "-C", str(tmp)], input=archive, check=True)
    os.symlink(ROOT / ".tools", tmp / ".tools")
    (tmp / ".lake").mkdir()
    os.symlink(ROOT / ".lake" / "packages", tmp / ".lake" / "packages")
    if (ROOT / ".lake" / "build").exists():
        # Lake decides what to rebuild from content hashes, so a copy is safe.
        shutil.copytree(ROOT / ".lake" / "build", tmp / ".lake" / "build", symlinks=True)
    if use_cache and SEED.exists():
        shutil.copytree(SEED, tmp / "target", symlinks=True,
                        ignore=lambda d, names: ["kani"] if Path(d) == SEED else [])


def save_seed(tmp):
    with LOCK:
        if SEED.exists():
            shutil.rmtree(SEED)
        if (tmp / "target").exists():
            shutil.copytree(tmp / "target", SEED, symlinks=True,
                            ignore=lambda d, names: ["kani"] if Path(d) == tmp / "target" else [])


def apply(path, old, new):
    text = path.read_text()
    n = text.count(old)
    if n != 1:
        raise SystemExit(f"mutant does not apply exactly once ({n} matches) in {path}")
    path.write_text(text.replace(old, new))


def env_for_copy():
    env = dict(os.environ)
    env.pop("CARGO_TARGET_DIR", None)
    env.setdefault("RUSTUP_HOME", subprocess.run(["rustup", "show", "home"], capture_output=True,
                                                 text=True).stdout.strip())
    return env


# ------------------------------------------------------------- mutants

class Ctx:
    def __init__(self, fp, done, limits, use_cache):
        self.fp, self.done, self.limits, self.use_cache = fp, done, limits, use_cache

    def timeout(self, method, ceiling):
        return self.limits.get(method, ceiling)


def with_evidence(method, status, *logs):
    """Downgrade FAIL to ERROR unless a log shows the tool reporting a violation."""
    if status != "FAIL":
        return status
    text = "".join(l.read_text(errors="replace") for l in logs if l.exists())
    return "FAIL" if re.search(EVIDENCE[method], text, re.M) else "ERROR"


def record(ctx, kind, m, method, status, secs, timeout, detail=""):
    rec = {"key": result_key(ctx.fp, m, method), "kind": kind, "mutant": m["id"],
           "name": m["name"], "file": m.get("file", "-"), "method": method, "status": status,
           "verdict": (verdict(status, method) if status in ("PASS", "FAIL", "TIMEOUT", "KILLED", "ERROR",
                                                 "UNSUPPORTED")
                       else status) + detail,
           "secs": round(secs, 1), "timeout": timeout,
           "at": datetime.now(timezone.utc).isoformat(timespec="seconds")}
    persist(rec)
    ctx.done[rec["key"]] = rec
    with LOCK:
        print(f"  {m['id']:5s} {method:30s} {rec['verdict']:36s} {secs:7.1f}s", flush=True)
    return rec


def pending(ctx, m, methods):
    return [x for x in methods if result_key(ctx.fp, m, x) not in ctx.done]


def impl_mutant(ctx, m):
    methods = [c for c, _, _ in IMPL_METHODS]
    if not pending(ctx, m, methods):
        return
    WORK.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=f"{m['id']}-", dir=WORK) as t:
        tmp = Path(t)
        make_copy(tmp, ctx.use_cache and m["id"] != "BASE")
        if m.get("old") is not None:
            apply(tmp / m["file"], m["old"], m["new"])
        env = env_for_copy()
        for method, cmd, ceiling in IMPL_METHODS:
            if result_key(ctx.fp, m, method) in ctx.done:
                continue
            timeout = ctx.timeout(method, ceiling)
            log = log_path(m["id"], method)
            if cmd is not None:
                status, secs = run(cmd, tmp, timeout, log, env)
                record(ctx, "impl", m, method, with_evidence(method, status, log), secs, timeout)
                continue
            status, secs = run(["scripts/aeneas_extract.sh"], tmp, min(300, timeout), log, env)
            if status == "FAIL":
                record(ctx, "impl", m, method, "not translated", secs, timeout)
            elif status != "PASS":
                record(ctx, "impl", m, method, status, secs, timeout)
            else:
                log2 = log_path(m["id"], method + " lean")
                status, secs2 = run(["scripts/lean_build.sh", "FizzBuzzRefinement"], tmp,
                                    timeout, log2, env)
                record(ctx, "impl", m, method, with_evidence(method, status, log2), secs + secs2,
                       timeout)
        if m["id"] == "BASE" and ctx.use_cache:
            save_seed(tmp)


def model_mutant(ctx, m):
    if not pending(ctx, m, MODEL_COLUMNS):
        return
    WORK.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=f"{m['id']}-", dir=WORK) as t:
        tmp = Path(t)
        # A full copy, so that the model-based test can replay the mutated
        # model against the (correct) Rust implementation.
        make_copy(tmp, ctx.use_cache)
        spec = tmp / "spec" / "quint" / "fizzbuzz.qnt"
        if m.get("old") is not None:
            apply(spec, m["old"], m["new"])
        quint = str(ROOT / ".tools" / "bin" / "quint")
        tlc = str(ROOT / "scripts" / "tlc_check.sh")
        apv = (ROOT / "scripts" / "toolchain.env").read_text().split("APALACHE_VERSION=v")[1].split()[0]
        checks = [
            ("quint typecheck", [quint, "typecheck", str(spec)], 120),
            ("quint simulation", [quint, "run", "--main", "fizzbuzz_15", "--invariant", "safety",
                                  "--max-steps", "40", "--max-samples", "500", str(spec)], 300),
            ("apalache (bounded, 33 steps)", [quint, "verify", "--main", "fizzbuzz_15",
                                              "--invariants", *INVARIANTS, "--max-steps", "33",
                                              "--apalache-version", apv, str(spec)], 900),
            ("tlc safety", [tlc, str(spec), "fizzbuzz_15", "invariant", "safety"], 600),
            ("tlc termination", [tlc, str(spec), "fizzbuzz_15", "property", "termination"], 600),
            ("tlc every number output", [tlc, str(spec), "fizzbuzz_15", "property",
                                         "everyNumberOutput"], 600),
            ("quint-connect MBT (vs correct Rust)", ["scripts/mbt.sh"], 600),
        ]
        for method, cmd, ceiling in checks:
            if result_key(ctx.fp, m, method) in ctx.done:
                continue
            timeout = ctx.timeout(method, ceiling)
            log = log_path(m["id"], method)
            env = env_for_copy()
            if method.startswith(("apalache", "tlc")):
                with APALACHE:
                    status, secs = run(cmd, tmp, timeout, log, env)
            else:
                status, secs = run(cmd, tmp, timeout, log, env)
            status = with_evidence(method, status, log)
            text = log.read_text(errors="replace")
            detail = ""
            if method.startswith("apalache") and status == "FAIL":
                hits = sorted({ln.split("❌", 1)[1].strip() for ln in text.splitlines() if "❌" in ln})
                if hits:
                    detail = ": " + ", ".join(hits)
                cex = sorted(tmp.glob("_apalache-out/**/violation*.itf.json"))
                if cex:
                    (OUT / "counterexamples").mkdir(parents=True, exist_ok=True)
                    shutil.copy2(cex[0], OUT / "counterexamples" / f"{m['id']}.itf.json")
            if method.startswith("tlc") and "Deadlock reached" in text:
                detail += " (deadlock)"
            if method.startswith("tlc") and "Temporal properties were violated" in text:
                detail += " (liveness)"
            record(ctx, "model", m, method, status, secs, timeout, detail)


# -------------------------------------------------------------- tables

def write_tables(ctx, kind, mutants, columns, name):
    rows = []
    for m in mutants:
        row = {"id": m["id"], "name": m["name"], "file": m.get("file", "-")}
        for c in columns:
            rec = ctx.done.get(result_key(ctx.fp, m, c))
            row[c] = rec["verdict"] if rec else "(not run)"
        rows.append(row)
    OUT.mkdir(parents=True, exist_ok=True)
    with open(OUT / f"{name}.tsv", "w") as fh:
        fh.write("\t".join(["id", "mutant", "file"] + columns) + "\n")
        for r in rows:
            fh.write("\t".join([r["id"], r["name"], r["file"]] + [r[c] for c in columns]) + "\n")
    with open(OUT / f"{name}.md", "w") as fh:
        fh.write("| id | mutant | " + " | ".join(columns) + " |\n")
        fh.write("|---|---|" + "---|" * len(columns) + "\n")
        for r in rows:
            fh.write(f"| {r['id']} | {r['name']} | " + " | ".join(r[c] for c in columns) + " |\n")


def learn_limits(ctx, base, columns):
    for c in columns:
        rec = ctx.done.get(result_key(ctx.fp, base, c))
        if rec:
            ctx.limits[c] = max(TIMEOUT_FLOOR, int(TIMEOUT_FACTOR * rec["secs"]) + 1)


def baseline_ok(ctx, base, columns):
    return all(ctx.done.get(result_key(ctx.fp, base, c), {}).get("status") == "PASS"
               for c in columns)


def run_family(ctx, kind, mutants, columns, worker, jobs, name):
    base = dict(BASELINE, file="spec/quint/fizzbuzz.qnt" if kind == "model" else "-")
    print(f"[{kind}] baseline", flush=True)
    worker(ctx, base)
    all_rows = [base] + mutants
    write_tables(ctx, kind, all_rows, columns, name)
    if not baseline_ok(ctx, base, columns):
        raise SystemExit(f"{kind} baseline failed: fix the environment before judging mutants")
    learn_limits(ctx, base, columns)
    print(f"[{kind}] timeouts: " + ", ".join(f"{c} {ctx.limits[c]}s" for c in columns), flush=True)
    pool = ThreadPoolExecutor(max_workers=jobs)
    try:
        futures = [pool.submit(worker, ctx, m) for m in mutants]
        for f in as_completed(futures):
            f.result()
            write_tables(ctx, kind, all_rows, columns, name)
    except BaseException:
        STOP.set()  # queued mutants must not start; running ones stop at their next command
        pool.shutdown(wait=True, cancel_futures=True)
        write_tables(ctx, kind, all_rows, columns, name)
        raise
    pool.shutdown(wait=True)
    write_tables(ctx, kind, all_rows, columns, name)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--mode", choices=["quick", "full"], default="full")
    ap.add_argument("--jobs", type=int, default=2, help="mutants verified in parallel")
    ap.add_argument("--only", default="", help="comma-separated mutant ids")
    ap.add_argument("--skip-impl", action="store_true")
    ap.add_argument("--skip-model", action="store_true")
    ap.add_argument("--fresh", action="store_true", help="discard recorded results")
    ap.add_argument("--no-cache", action="store_true", help="do not seed Cargo target dirs")
    ap.add_argument("--memory", default="8G", help="memory cap per command (systemd scope)")
    ap.add_argument("--check-applicable", action="store_true",
                    help="only check that every mutant applies exactly once to the working tree")
    a = ap.parse_args()
    if a.check_applicable:
        spec = json.loads((Path(__file__).parent / "mutants.json").read_text())
        bad = 0
        for m in spec["implementation"] + spec["model"]:
            path = ROOT / m.get("file", "spec/quint/fizzbuzz.qnt")
            n = path.read_text().count(m["old"])
            if n != 1:
                print(f"{m['id']}: {n} matches in {path.relative_to(ROOT)}")
                bad = 1
        print("all mutants apply exactly once" if not bad else "FAIL: some mutants do not apply")
        return bad
    global MEMORY
    MEMORY = a.memory

    only = set(filter(None, a.only.split(",")))
    spec = json.loads((Path(__file__).parent / "mutants.json").read_text())
    pick = lambda m: (not only or m["id"] in only) and (a.mode == "full" or m["id"] in QUICK)
    LOGS.mkdir(parents=True, exist_ok=True)
    global COMMIT
    COMMIT = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ROOT, check=True,
                            capture_output=True, text=True).stdout.strip()
    dirty = subprocess.run(["git", "status", "--porcelain", "--", *RELEVANT], cwd=ROOT,
                           capture_output=True, text=True).stdout.strip()
    if dirty:
        print("note: uncommitted changes are NOT part of this run (it verifies HEAD)", flush=True)
    ctx = Ctx(source_fingerprint(COMMIT), load_state(a.fresh), {}, not a.no_cache)
    print(f"commit {COMMIT[:12]}; source fingerprint {ctx.fp[:12]}; {len(ctx.done)} recorded "
          f"results; mode {a.mode}; jobs {a.jobs}", flush=True)
    (OUT / "commit.txt").write_text(COMMIT + "\n")

    def on_signal(signum, frame):
        STOP.set()
        with LOCK:
            running = list(ACTIVE)
        for pgid, unit in running:
            kill_unit(unit)
            kill_group(pgid)
        raise KeyboardInterrupt

    signal.signal(signal.SIGINT, on_signal)
    signal.signal(signal.SIGTERM, on_signal)
    try:
        if not a.skip_impl:
            run_family(ctx, "impl", [m for m in spec["implementation"] if pick(m)],
                       [c for c, _, _ in IMPL_METHODS], impl_mutant, a.jobs, "implementation_matrix")
        if not a.skip_model:
            run_family(ctx, "model", [m for m in spec["model"] if pick(m)], MODEL_COLUMNS,
                       model_mutant, a.jobs, "model_matrix")
    except KeyboardInterrupt:
        print("interrupted; recorded results are kept in " + str(STATE.relative_to(ROOT)) +
              "; rerun the same command to resume", flush=True)
        return 130
    return 0


if __name__ == "__main__":
    sys.exit(main())
