#!/usr/bin/env python3
# U6: list, for C3o n=30 m=2 a=1e-4 on FX1's grids (both orders), the instances where it disagrees with the beam-only
# truth B (SW silent, MNW warned) and with FX1's 3-pass truth F (SW silent); input out/grids_*.tsv (base tree).
# LOSS=r1 (default; R1's loss for the probe and the beam) or LOSS=k (the kernel's). beamloss.jl re-measures the
# order-4 SW-silent ones.
import sys, os
LOSS = os.environ.get("LOSS", "r1")
rows = []
for path in sys.argv[1:]:
    for line in open(path):
        if line.startswith("grid\t") or "FAILED" in line:
            continue
        f = line.rstrip("\n").split("\t")
        g, order, label, route, sc, q, w0, pr, b, rb = f[:10]
        probes = [tuple(int(x) for x in p.split(",")) for p in pr.split(";")]
        rows.append((g, int(order), label, sc == "1", float(q), w0 == "1", probes, tuple(int(x) for x in b.split(","))))
def c3o(r):
    kd, kt = (r[6][2][1], r[6][2][3]) if LOSS == "k" else (r[6][2][0], r[6][2][2])
    return r[3] and 0 < kd <= 30 and (kt == 0 or kt >= 2 * kd)
for order in (4, 2):
    for r in rows:
        g, o, label, sc, q, w0, pr, b = r
        if o != order or not g.startswith("FX1"):
            continue
        w = c3o(r)
        off = 1 if LOSS == "r1" else 0         # beam counts: (dk400 k, r1, tw400 k, r1, dk2000@3 k, r1, tw2000@3 k, r1)
        bd, bt, fd, ft = b[0 + off], b[2 + off], b[4 + off], b[6 + off]
        tb = "MNW" if bd == 400 else ("SW" if bt == 400 else "IND")
        tf = "MNW" if fd == 2000 else ("SW" if ft == 2000 else "IND")
        tags = []
        if tb == "SW" and not w: tags.append("B-SW-silent")
        if tb == "MNW" and w: tags.append("B-MNW-warned")
        if tf == "SW" and not w: tags.append("F-SW-silent")
        if tags:
            print("%s o%d %-40s %-28s C0 %d q %.3g probe1e-4(dk,tw) r1 %s kernel %s probe1e-3 r1 %s beam400@100 %d/%d beam2000@3 %d/%d" % (
                g, o, label, ",".join(tags), w0, q, (pr[2][0], pr[2][2]), (pr[2][1], pr[2][3]), (pr[3][0], pr[3][2]), bd, bt, fd, ft))
