#!/usr/bin/env python3
"""U0: per-arm readings (new metric) of selected instances (regex), tree 65d772b: per turn, each arm's worst
d_c / (C_A(P) max(envX_c, 1)) with its coordinate, and G's cc/(32 max(envT,1)). Usage: u0_perarm.py REGEX tag..."""
import sys, re, math
sys.path.insert(0, "/tmp/claude-octopus-sb1/U0/probes")
from u0_post import load, COORDS
rx = re.compile(sys.argv[1])
insts, rows, J = load(sys.argv[2:])
print(f"# u0_perarm.py {' '.join(sys.argv[1:])}")
for k in sorted(J):
    if not rx.search(k[0]):
        continue
    cells = []
    for t in sorted(J[k]):
        r = J[k][t]
        out = []
        for arm in ("dcpu", "dgpu"):
            best = (0.0, "-", 0.0)
            for c in COORDS:
                q = r["per"][c]["q"]["new"]
                X = q["envX"] if not math.isnan(q["envX"]) else 1.0
                v = q[arm] / (r["CA"] * max(X, 1.0)) if not math.isnan(q[arm]) else float("nan")
                if not math.isnan(v) and v > best[0]:
                    best = (v, c, q[arm])
            out.append(f"{arm[1:]} {best[0]:.3g} ({best[1]} {best[2]:.4g})")
        cells.append(f"t{t}: " + ", ".join(out) + f", G {r['new']['gratio']:.3g} ({r['new']['gc']})")
    print(f"{k[0]} [{k[1]}] N {k[2]}: " + " | ".join(cells))
