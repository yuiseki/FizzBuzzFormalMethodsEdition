#!/usr/bin/env python3
"""Report `sorry`, `admit`, `sorryAx`, `native_decide` and `axiom` declarations
in Lean code, ignoring comments and string literals (documentation is allowed
to *mention* them). Exit 1 if any is found."""
import re
import sys
from pathlib import Path

TOKENS = re.compile(r"\b(sorry|admit|sorryAx|native_decide)\b|^\s*(private\s+|protected\s+)?axiom\s",
                    re.M)


def strip(src: str) -> str:
    out, i, depth, n = [], 0, 0, len(src)
    while i < n:
        if src.startswith("/-", i):
            depth += 1
            i += 2
        elif depth and src.startswith("-/", i):
            depth -= 1
            i += 2
        elif depth:
            out.append("\n" if src[i] == "\n" else " ")
            i += 1
        elif src.startswith("--", i):
            while i < n and src[i] != "\n":
                i += 1
        elif src[i] == '"':
            j = i + 1
            while j < n and src[j] != '"':
                j += 2 if src[j] == "\\" else 1
            out.append('""')
            i = j + 1
        else:
            out.append(src[i])
            i += 1
    return "".join(out)


bad = 0
for root in sys.argv[1:]:
    for p in sorted(Path(root).rglob("*.lean")):
        code = strip(p.read_text())
        for m in TOKENS.finditer(code):
            line = code.count("\n", 0, m.start()) + 1
            print(f"{p}:{line}: {m.group(0).strip()}")
            bad = 1
sys.exit(bad)
