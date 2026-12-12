#!/usr/bin/env python3
# U7: summarize twinamp.jl (the order-2 warned instances' `:exact` twins): per grid, the warned instances whose twin keeps
# the probe 100 passes, split by how far off the axis it carries it (max |x|, |y|) and by whether the twin is linearly
# unstable on the axis (|cos mu| > 1 in a plane); the same for the instances truth P calls SW (the silent losses).
# usage: python3 twinamp_score.py <bulk>/grids/grids_*.tsv -- <bulk>/twinamp/twinamp_*.tsv
import sys, collections
argv = sys.argv[1:]
cut = argv.index("--")
grids, amps = argv[:cut], argv[cut + 1:]
sw = set()
for path in grids:
    for line in open(path):
        if line.startswith("grid\t"):
            continue
        f = line.rstrip("\n").split("\t")
        pr = [tuple(int(x) for x in q.split(",")) for q in f[7].split(";")]
        b = [int(x) for x in f[8].split(",")]
        kd, kt = pr[2][0], pr[2][2]
        bd, bt = b[1], b[3]
        if (kd > 0 or bd < 400) and kt == 0 and bt == 400:
            sw.add((f[0], f[2]))
rows = []
for path in amps:
    for line in open(path):
        if line.startswith("grid\t"):
            continue
        g, label, k, mx, my, ctx, cty, cdx, cdy = line.rstrip("\n").split("\t")
        rows.append(dict(g=g, label=label, kept=int(k) == 0, m=max(float(mx), float(my)),
                         unstable=abs(float(ctx)) > 1 or abs(float(cty)) > 1, sw=(g, label) in sw))
print("warned instances:", len(rows))
bands = [(0, 1e-3, "<1 mm"), (1e-3, 1e-2, "1 mm-1 cm"), (1e-2, 1e-1, "1-10 cm"), (1e-1, 1.0001, "10 cm-1 m")]
for g in ["G1o2", "G2o2", "G3o2", "FX1a", "FX1b", "IG2a", "IG2b"]:
    rs = [r for r in rows if r["g"] == g]
    if not rs:
        continue
    kept = [r for r in rs if r["kept"]]
    c = collections.Counter()
    for r in kept:
        for lo, hi, name in bands:
            if lo <= r["m"] < hi:
                c[name] += 1
    print("%s: warned %d; the twin keeps the probe 100 passes on %d, its max |x|,|y| %s; of those linearly unstable on the axis %d" % (
        g, len(rs), len(kept), ", ".join("%s %d" % (n, c[n]) for _, _, n in bands), sum(r["unstable"] for r in kept)))
    s = [r for r in rs if r["sw"]]
    cs = collections.Counter()
    for r in s:
        for lo, hi, name in bands:
            if lo <= r["m"] < hi:
                cs[name] += 1
    print("   of the warned, truth P's SW: %d, the twin's max %s; linearly unstable twin %d" % (
        len(s), ", ".join("%s %d" % (n, cs[n]) for _, _, n in bands), sum(r["unstable"] for r in s)))
print("\nSW warned instances whose twin carries the probe beyond 10 cm (all listed):")
for r in rows:
    if r["sw"] and r["m"] >= 0.1:
        print("  %s %-46s twin max %.3g m, linearly unstable %s" % (r["g"], r["label"], r["m"], r["unstable"]))
