#!/usr/bin/env python3
# U6: join agree.jl's output (the tree with the change) with grids.jl's (the base tree's probes): does the compile
# warn exactly where the probe's C3o (n 30, margin 2, amplitude 1e-4, R1's loss) says, at order 4, and never at
# order 2? And where it warns, does the remedy nst keep the class point's 400 particles 100 passes where the twin does?
# usage: python3 agree.py <grids dir> <agree dir>
import sys, glob, collections
gd, ad = sys.argv[1], sys.argv[2]
probe = {}
for p in glob.glob(gd + "/grids_*.tsv"):
    for line in open(p):
        if line.startswith("grid\t"):
            continue
        f = line.rstrip("\n").split("\t")
        pr = [tuple(int(x) for x in q.split(",")) for q in f[7].split(";")]
        kd, kt = pr[2][0], pr[2][2]
        c3o = f[4] == "1" and 0 < kd <= 30 and (kt == 0 or kt >= 2 * kd)
        probe[(f[0], int(f[1]), f[2])] = (c3o, kd, kt)
c = collections.Counter(); bad = []; cure = collections.Counter(); notcured = []
for p in glob.glob(ad + "/agree_*.tsv"):
    for line in open(p):
        f = line.rstrip("\n").split("\t")
        key = (f[0], int(f[1]), f[2])
        if f[3] == "ERR":
            bad.append(("ERR", key, f[4])); continue
        warned = int(f[3]) > 0
        exp, kd, kt = probe[key]
        if key[1] == 2:
            c["order2 warned" if warned else "order2 silent"] += 1
            continue
        c[("agree" if warned == exp else "DISAGREE")] += 1
        if warned != exp:
            bad.append((key, warned, exp, kd, kt, f[4]))
        if warned:
            if f[5] == "None" or f[5] == "nothing":
                cure["no remedy up to 64"] += 1
            else:
                bd, bt = (int(x) for x in f[6].split("/"))
                if bd == 400:
                    cure["remedy keeps the 400 (R1 loss) 100 passes"] += 1
                elif bt < 400:
                    cure["remedy: both lose beam (the optics')"] += 1
                else:
                    cure["remedy: drift-kick loses beam the twin keeps"] += 1
                    notcured.append((key, f[5], f[6]))
print("order-4 instances, implementation against the probe's C3o:", dict(c))
for b in bad[:50]:
    print("  ", b)
print("remedies:", dict(cure))
for n in notcured[:40]:
    print("   not cured:", n)
