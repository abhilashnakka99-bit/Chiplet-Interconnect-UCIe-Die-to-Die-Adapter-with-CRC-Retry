#!/usr/bin/env python3
"""Summarise Verilator line/toggle/branch coverage for the RTL files only.

usage: codecov_report.py <report.md> <coverage.dat> [more.dat ...]
Points of identical RTL source (same file/line/column/comment) are merged
across instances (die A and die B), so the numbers describe the design.
"""
import collections, re, sys

report, dats = sys.argv[1], sys.argv[2:]
pts = {}
rx = re.compile(r"^C '(.*)' (\d+)$")
lines = (l for d in dats for l in open(d, encoding="latin-1"))
for line in lines:
    m = rx.match(line.strip())
    if not m:
        continue
    fields = dict(kv.split("\x02", 1) for kv in m.group(1).split("\x01") if "\x02" in kv)
    f = fields.get("f", "")
    if "/rtl/" not in "/" + f:
        continue
    key = (f.split("rtl/")[-1], fields.get("t", "?"), fields.get("l"), fields.get("n", ""),
           fields.get("o", ""), fields.get("S", ""))
    pts[key] = pts.get(key, 0) + int(m.group(2))

by = collections.defaultdict(lambda: [0, 0])
tot = collections.defaultdict(lambda: [0, 0])
for (f, t, *_), n in pts.items():
    by[(f, t)][1] += 1
    tot[t][1] += 1
    if n:
        by[(f, t)][0] += 1
        tot[t][0] += 1

types = sorted(tot)
out = ["# RTL code coverage (Verilator)", "",
       "Merged over the regression; die A and die B instances combined.", "",
       "| File | " + " | ".join(types) + " |", "|---|" + "---|" * len(types)]
for f in sorted({f for f, _ in by}):
    cells = []
    for t in types:
        c, n = by[(f, t)]
        cells.append(f"{100.0*c/n:.1f}% ({c}/{n})" if n else "-")
    out.append(f"| {f} | " + " | ".join(cells) + " |")
cells = [f"**{100.0*tot[t][0]/tot[t][1]:.1f}%** ({tot[t][0]}/{tot[t][1]})" for t in types]
out.append("| **TOTAL** | " + " | ".join(cells) + " |")
open(report, "w").write("\n".join(out) + "\n")
print("\n".join(out))
