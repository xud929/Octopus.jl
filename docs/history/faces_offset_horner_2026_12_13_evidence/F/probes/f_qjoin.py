# python3 -I f_qjoin.py <qresidue.out> <f_read outputs>... (unit F, 2026-12-13; review lead RV4-8): each curved instance's
# axes residue (f_qresidue.jl) beside its reading (f_read.jl's COORD lines: the worst d over x and px, and z), sorted by
# the reading, and the rank correlation of the two.
import re
import sys

q = {}
for line in open(sys.argv[1]):
    m = re.match(r"QRES (\S+) (.*?) \| qerr (\S+) eps identity (\S+)", line)
    if m:
        q[(m.group(1), m.group(2))] = (float(m.group(3)), m.group(4))
d = {}
for path in sys.argv[2:]:
    for line in open(path):
        m = re.match(r"COORD (\S+) \d+ (.*?) \| (\S+) d=(\S+)", line)
        if m and m.group(3) in ("x", "px"):
            k = (m.group(1), m.group(2))
            d[k] = max(d.get(k, 0.0), float(m.group(4)))
for T in ("Float64", "Float32"):
    rows = sorted(((d[k], q[k][0], q[k][1], k[1]) for k in d if k in q and k[0] == T))
    print("# %s: %d instances; reading (worst of x, px, ulps of scale, 400 particles) | axes residue (eps) | identity | label" % (T, len(rows)))
    for r in rows:
        print("%-7s %9.1f | %8.3g | %-5s | %s" % (T, r[0], r[1], r[2], r[3]))
    n = len(rows)
    if n > 2:
        ra = {v: i for i, v in enumerate(sorted(r[0] for r in rows))}
        rb = sorted(r[1] for r in rows)
        rb = {v: i for i, v in enumerate(rb)}
        da = [ra[r[0]] for r in rows]
        db = [rb[r[1]] for r in rows]
        ma, mb = sum(da) / n, sum(db) / n
        cov = sum((a - ma) * (b - mb) for a, b in zip(da, db))
        va = sum((a - ma) ** 2 for a in da) ** 0.5
        vb = sum((b - mb) ** 2 for b in db) ** 0.5
        print("# %s rank correlation of reading and axes residue: %.3f" % (T, cov / (va * vb) if va * vb else float('nan')))
