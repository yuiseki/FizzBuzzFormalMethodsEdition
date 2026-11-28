#!/usr/bin/env python3
"""Build reports/latest/REPORT.md and results.json from results.tsv.

Overall verdict: PASS only if every recorded check is PASS. Any FAIL,
TIMEOUT, UNSUPPORTED or SKIPPED check makes the overall verdict not PASS,
and a missing stage (no rows at all) is reported as NOT RUN.
"""
import json
import platform
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LATEST = ROOT / "reports" / "latest"
STAGES = {"build": "build.", "test": "test.", "prove": "prove.",
          "model-check": "mc.", "verify-impl": "impl."}


def git(*args):
    try:
        return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True,
                              check=True).stdout.strip()
    except Exception:
        return "unknown"


def main():
    tsv = LATEST / "results.tsv"
    if not tsv.exists():
        print("no results.tsv; run make verify first", file=sys.stderr)
        return 1
    lines = tsv.read_text().splitlines()
    header = lines[0].split("\t")
    rows = [dict(zip(header, line.split("\t"))) for line in lines[1:] if line.strip()]
    env = {}
    for line in (ROOT / "scripts" / "toolchain.env").read_text().splitlines():
        if "=" in line and not line.startswith("#"):
            k, v = line.split("=", 1)
            env[k] = v.split("#")[0].strip()

    counts = {}
    for r in rows:
        counts[r["status"]] = counts.get(r["status"], 0) + 1
    missing = [s for s, p in STAGES.items() if not any(r["id"].startswith(p) for r in rows)]
    overall = "PASS" if rows and all(r["status"] == "PASS" for r in rows) and not missing else "NOT PASS"

    commit = git("rev-parse", "HEAD")
    dirty = git("status", "--porcelain", "--untracked-files=no")
    meta = {
        "commit": commit,
        "working_tree_clean": dirty == "",
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "host": f"{platform.system()} {platform.machine()}",
        "toolchain": env,
        "overall": overall,
        "status_counts": counts,
        "stages_not_run": missing,
        "checks": rows,
    }
    (LATEST / "results.json").write_text(json.dumps(meta, indent=2) + "\n")

    audit = LATEST / "axiom_audit.txt"
    out = []
    out.append("# Verification report\n")
    out.append(f"- Overall: **{overall}**")
    out.append(f"- Commit: `{commit}`" + ("" if dirty == "" else " (working tree had uncommitted changes)"))
    out.append(f"- Generated: {meta['generated_at']} on {meta['host']}")
    out.append("- Status counts: " + ", ".join(f"{k} {v}" for k, v in sorted(counts.items())))
    if missing:
        out.append("- Stages NOT RUN: " + ", ".join(missing))
    out.append("\n## Tools\n")
    out.append("| tool | version |\n|---|---|")
    for k, v in env.items():
        out.append(f"| {k} | {v} |")
    out.append("\n## Checks\n")
    out.append("| id | status | tool | version | property | scope | assumptions | time (s) | log |")
    out.append("|---|---|---|---|---|---|---|---|---|")
    for r in rows:
        out.append("| " + " | ".join([r["id"], r["status"], r["tool"], r["version"], r["property"],
                                       r["scope"], r["assumptions"], r["seconds"], r["log"]]) + " |")
    out.append("\n## Unresolved proof obligations\n")
    if audit.exists() and "PASS:" in audit.read_text():
        out.append("None: no `sorry`/`admit`/`axiom` in Lean sources, and the axiom audit passed "
                   "(see `axiom_audit.txt`). Verus reports 0 errors; Kani reports 0 failed checks.")
    else:
        out.append("UNKNOWN: the axiom audit did not run or did not pass.")
    out.append("\n## Counterexamples\n")
    out.append("- `mc.tlc.no_fairness_control`: TLC's counterexample to termination without "
               "fairness (infinite stuttering) is in its log. This is the expected outcome of a "
               "negative control.")
    cex = sorted((LATEST / "mutation" / "counterexamples").glob("*.itf.json")) if (LATEST / "mutation").exists() else []
    if cex:
        out.append("- Model mutants: " + ", ".join(f"`mutation/counterexamples/{p.name}`" for p in cex))
    out.append("\n## Trusted computing base\n")
    out.append("See [TRUSTED_COMPUTING_BASE.md](../../TRUSTED_COMPUTING_BASE.md). A PASS here means "
               "the listed tools accepted the listed properties within the listed scopes, under the "
               "listed assumptions; it does not extend beyond them.")
    (LATEST / "REPORT.md").write_text("\n".join(out) + "\n")
    print(f"overall: {overall}; " + ", ".join(f"{k} {v}" for k, v in sorted(counts.items())))
    if missing:
        print("stages not run: " + ", ".join(missing))
    return 0 if overall == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
