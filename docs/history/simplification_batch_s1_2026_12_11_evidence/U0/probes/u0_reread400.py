#!/usr/bin/env python3
"""U0: the re-read at N = 400 (the suite's count) of every instance-precision within a factor 2 of a bound at N = 2000
(max over its judged turns of X's or G's ratio >= 0.5, new metric), tree 65d772b. Prints both readings and whether the
verdict (X, G) differs. Usage: u0_reread400.py "<tags at 2000>" "<tags at 400>" """
import sys, math
sys.path.insert(0, "/tmp/claude-octopus-sb1/U0/probes")
from u0_post import load

_, _, J2 = load(sys.argv[1].split(","))
_, _, J4 = load(sys.argv[2].split(","))


def rd(J, k):
    best = (0.0, "-")
    xs = gs = True
    for t, r in J[k].items():
        x = r["new"]["xratio"] if r["new"]["X"] is not None else 0.0
        g = r["new"]["gratio"]
        if x > best[0]:
            best = (x, f"X {x:.3g} {r['new']['xc']} t{t}")
        if g > best[0]:
            best = (g, f"G {g:.3g} {r['new']['gc']} t{t}")
        xs &= (r["new"]["X"] is not False)
        gs &= (r["new"]["G"] is not False)
    return best, xs, gs


print(f"# u0_reread400.py: N = 2000 ({sys.argv[1]}) against N = 400 ({sys.argv[2]}), tree 65d772b")
n = diff = 0
for k in sorted(J2):
    if k[2] != 2000:
        continue
    (v2, w2), x2, g2 = rd(J2, k)
    if v2 < 0.5:
        continue
    n += 1
    k4 = (k[0], k[1], 400)
    if k4 not in J4:
        print(f"  {k[0]} [{k[1]}]: 2000 {w2} | 400 NOT MEASURED"); continue
    (v4, w4), x4, g4 = rd(J4, k4)
    changed = (x2, g2) != (x4, g4)
    diff += changed
    print(f"  {k[0]} [{k[1]}]: 2000 {w2} (X {'pass' if x2 else 'FAIL'}, G {'pass' if g2 else 'FAIL'}) | 400 {w4} (X {'pass' if x4 else 'FAIL'}, G {'pass' if g4 else 'FAIL'})"
          f"{' | VERDICT DIFFERS' if changed else ''}")
print(f"{n} instance-precisions within a factor 2 of a bound at N = 2000; verdict differs at N = 400 on {diff}")
