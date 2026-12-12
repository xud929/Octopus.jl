# Unit U3 (2026-12-11), PROBE ONLY: tabulate u3_instances.jl outputs side by side.
# Usage: python3 u3_table.py base.out new.out [new2.out ...]  -> one line per instance, precision and turn count:
# X cpu, X cuda (multiples of C_A max(envX, 1)), G (multiples of 32 max(envT, 1)), per file; the family by the
# kernel's eta (>= 0.2: "elliptic"; 4.4e-4 <= eta < 0.2: "near round" (Float64's switch edge); below: "series"; a
# round beam (eta 0) or a line: its label decides).
import re, sys
def read(path):
    rows = {}
    for line in open(path):
        if not line.startswith("ROW |"):
            continue
        f = [x.strip() for x in line.split("|")]
        label, T = f[1], f[2]
        if f[3].startswith("ERROR"):
            rows[(label, T, "-")] = dict(err=f[3]); continue
        eta = float(f[3].split()[1]); t = f[5].split()[1]
        xc = float(f[7].split()[2]); xg = float(f[8].split()[2]); g = float(f[10].split()[1])
        rows[(label, T, t)] = dict(eta=eta, xc=xc, xg=xg, g=g, verdict=f[13], xcs=f[7], xgs=f[8], gs=f[10])
    return rows
files = sys.argv[1:]
data = [read(p) for p in files]
keys = list(data[0].keys())
for d in data[1:]:
    keys += [k for k in d if k not in keys]
def fam(r):
    e = r.get("eta", float("nan"))
    if e != e: return "line"
    if e >= 0.2: return "eta>=0.2"
    if e >= 4.4e-4: return "near-round"
    return "below-edge"
print("# files: " + " | ".join(files))
print(("%-74s %-7s %-2s %-10s " % ("instance", "T", "t", "family") + " ".join("%-24s" % ("X cpu/X cuda/G #%d" % i) for i in range(len(files)))).rstrip())
for k in keys:
    base = next((d[k] for d in data if k in d), {})
    cells = []
    for d in data:
        r = d.get(k)
        if r is None: cells.append("%-24s" % "-")
        elif "err" in r: cells.append("%-24s" % "ERROR")
        else: cells.append("%-24s" % ("%.3g/%.3g/%.3g %s" % (r["xc"], r["xg"], r["g"], "ok" if r["verdict"] == "PASS" else "FAIL")))
    print(("%-74s %-7s %-2s %-10s " % (k[0][:74], k[1], k[2], fam(base) if "err" not in base else "-") + " ".join(cells)).rstrip())
