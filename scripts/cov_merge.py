#!/usr/bin/env python3
"""Merge per-test functional-coverage files (group|bin|hits) into one report.

usage: cov_merge.py <cov_dir> <report.md>
"""
import collections, glob, os, sys

cov_dir, report = sys.argv[1], sys.argv[2]
hits = collections.OrderedDict()          # (group, bin) -> total hits
who = collections.defaultdict(set)        # (group, bin) -> tests that hit it
files = sorted(glob.glob(os.path.join(cov_dir, "*.cov")))
for f in files:
    test = os.path.basename(f).rsplit("_s", 1)[0]
    for line in open(f):
        parts = line.strip().split("|")
        if len(parts) != 3:
            continue
        g, b, n = parts[0], parts[1], int(parts[2])
        hits[(g, b)] = hits.get((g, b), 0) + n
        if n:
            who[(g, b)].add(test)

groups = collections.OrderedDict()
for (g, b), n in hits.items():
    groups.setdefault(g, []).append((b, n))

tot = sum(len(v) for v in groups.values())
cov = sum(1 for v in groups.values() for _, n in v if n)
out = ["# Functional coverage report", "",
       f"Merged from {len(files)} test runs.  **Total: {cov}/{tot} bins = "
       f"{100.0*cov/max(tot,1):.1f}%**", "",
       "| Coverage group | Covered | % |", "|---|---|---|"]
for g, v in groups.items():
    c = sum(1 for _, n in v if n)
    out.append(f"| {g} | {c}/{len(v)} | {100.0*c/len(v):.1f}% |")
out.append("")
for g, v in groups.items():
    out += [f"## {g}", "", "| Bin | Hits | Hit by |", "|---|---|---|"]
    for b, n in v:
        mark = "" if n else " **(HOLE)**"
        tests = ", ".join(sorted(t.replace("ucie_", "").replace("_test", "")
                                 for t in who[(g, b)]))
        out.append(f"| `{b}`{mark} | {n} | {tests} |")
    out.append("")
open(report, "w").write("\n".join(out))
print(f"Functional coverage: {cov}/{tot} bins = {100.0*cov/max(tot,1):.1f}%  -> {report}")
holes = [f"{g}:{b}" for g, v in groups.items() for b, n in v if not n]
if holes:
    print("Holes:", ", ".join(holes))
