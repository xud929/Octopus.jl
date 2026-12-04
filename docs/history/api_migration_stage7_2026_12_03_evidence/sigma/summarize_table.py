#!/usr/bin/env python3
"""The sigma table's summary (sigma_summary.txt) and the kept sites (kept_sites.tsv) from the final table and the
mover's applied output: counts by group and status, per-file move counts, every kept site with its reason."""
import csv, re, sys
from collections import Counter, defaultdict
table, applied, out_summary, out_kept = sys.argv[1:5]
rows = list(csv.DictReader(open(table), delimiter="\t"))
c = Counter((r["group"], r["status"]) for r in rows)
lines = [f"rows {len(rows)}", "group/status counts:"]
for k in sorted(c):
    lines.append(f"  {k[0]:7s} {k[1]:18s} {c[k]}")
moves = [l for l in open(applied) if l.startswith("MOVE")]
keeps = [l for l in open(applied) if l.startswith("KEEP")]
def site_of(l):
    """(file, census line) of a MOVE/KEEP line: `file:<call line> census=<L>` (the mover since its report fix) or `file:<L>`."""
    tok = l.split()
    m = re.search(r"census=(\d+)", l)
    file, line = tok[1].rsplit(":", 1)
    return file, (m.group(1) if m else line)
per_file = Counter(site_of(l)[0] for l in moves)
lines.append(f"moved calls {len(moves)} in {len(per_file)} files:")
for f, n in sorted(per_file.items(), key=lambda t: (-t[1], t[0])):
    lines.append(f"  {n:4d} {f}")
kc = Counter(l.strip().split("|")[-1].strip() for l in keeps)
lines.append("kept calls " + str(len(keeps)) + ": " + ", ".join(f"{k} {v}" for k, v in sorted(kc.items())))
lines.append("run-time valued rows: " + str(sum(1 for r in rows if r["beta_source"] == "run-time")))
lines.append("instantiated rows: " + str(sum(1 for r in rows if "instantiated" in r["T"])))
open(out_summary, "w").write("\n".join(lines) + "\n")
by_site = defaultdict(list)
for r in rows:
    by_site[(r["file"], int(r["line"]))].append(r)
with open(out_kept, "w") as f:
    w = csv.writer(f, delimiter="\t", lineterminator="\n")
    w.writerow(("file", "line", "head", "group", "decision", "statuses", "worst_ulps", "note", "testset"))
    for l in keeps:
        decision = l.strip().split("|")[-1].strip()
        file, line = site_of(l)
        rs = by_site.get((file, int(line)), [])
        statuses = ";".join(sorted({r["status"] for r in rs}))
        worst = max([float(x) for r in rs for x in re.findall(r"-?\d+(?:\.\d+)?", r.get("ulps") or "")] or [0])
        note = "; ".join(sorted({r["note"] for r in rs if r["note"] and r["note"] != "-"}))[:160]
        head = rs[0]["head"] if rs else ""; group = rs[0]["group"] if rs else ""; title = rs[0]["testset"] if rs else ""
        w.writerow((file, line, head, group, decision, statuses, f"{worst:g}", note, title))
print("\n".join(lines))
