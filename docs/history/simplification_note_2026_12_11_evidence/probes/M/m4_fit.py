#!/usr/bin/env python3
# M4 analysis: read the ROW lines of m4_case_l.jl's output and fit each backend's distance from exact against the
# number of element passes P = elements x turns (elements = 10 ncell + 1): d = a P (linear accumulation), d = b sqrt(P)
# (a random walk of roundings), and the free power law d = c P^alpha; per precision, on the worst coordinate of
# max(CPU, CUDA) and on each coordinate. Scatter: max/min of d/P and of d/sqrt(P) over the points, and the rms of
# log(d / fit). Usage: m4_fit.py <m4 output file>
import math, re, sys

rows = []
for line in open(sys.argv[1]):
    if not line.startswith("ROW |"):
        continue
    f = [s.strip() for s in line.split("|")]
    T = f[1]
    cells = int(f[2].split()[1]); elements = int(f[3].split()[1]); turns = int(f[4].split()[1]); passes = int(f[5].split()[1])
    alive = f[6].split()[1]
    def kv(s):
        return {k: float(v) for k, v in (p.split("=") for p in s.split()[1:])}
    cpu, gpu, cc, envT, envX = kv(f[7]), kv(f[8]), kv(f[9]), kv(f[10]), kv(f[11])
    rows.append(dict(T=T, cells=cells, elements=elements, turns=turns, P=passes, alive=alive, cpu=cpu, gpu=gpu, cc=cc, envT=envT, envX=envX))

coords = ["x", "px", "y", "py", "z", "pz"]

def fits(pts):
    # pts: list of (P, d), d > 0
    pts = [(P, d) for P, d in pts if d > 0]
    lin = [d / P for P, d in pts]
    sq = [d / math.sqrt(P) for P, d in pts]
    a = math.exp(sum(math.log(v) for v in lin) / len(lin))      # geometric-mean coefficient
    b = math.exp(sum(math.log(v) for v in sq) / len(sq))
    xs = [math.log(P) for P, _ in pts]; ys = [math.log(d) for _, d in pts]
    mx, my = sum(xs) / len(xs), sum(ys) / len(ys)
    sxx = sum((x - mx) ** 2 for x in xs); sxy = sum((x - mx) * (y - my) for x, y in zip(xs, ys))
    alpha = sxy / sxx; c = math.exp(my - alpha * mx)
    rms = lambda res: math.sqrt(sum(r * r for r in res) / len(res))
    r_lin = rms([math.log(d / (a * P)) for P, d in pts])
    r_sq = rms([math.log(d / (b * math.sqrt(P))) for P, d in pts])
    r_pow = rms([math.log(d / (c * P ** alpha)) for P, d in pts])
    return dict(a=a, b=b, alpha=alpha, c=c, lin_spread=max(lin) / min(lin), sq_spread=max(sq) / min(sq),
                r_lin=r_lin, r_sq=r_sq, r_pow=r_pow, n=len(pts))

for T in ("Float64", "Float32"):
    rs = [r for r in rows if r["T"] == T]
    if not rs:
        continue
    print(f"== {T}: {len(rs)} points (cells x turns) ==")
    print(f"{'cells':>5} {'turns':>5} {'passes':>6} {'alive':>15} | {'max(CPU,CUDA) worst':>22} | {'per pass':>8} | {'/sqrt(P)':>8} | {'envX':>6} | {'C_A max(envX,1)':>8} | {'envT':>7} | {'CPU-CUDA':>8}")
    for r in sorted(rs, key=lambda r: (r["cells"], r["turns"])):
        d = {c: max(r["cpu"][c], r["gpu"][c]) for c in coords}
        cw = max(coords, key=lambda c: d[c])
        X = max(r["envX"].values()); ET = max(r["envT"].values()); CC = max(r["cc"].values())
        print(f"{r['cells']:>5} {r['turns']:>5} {r['P']:>6} {r['alive']:>15} | {d[cw]:>14.4g} {cw:>7} | {d[cw]/r['P']:>8.3f} | {d[cw]/math.sqrt(r['P']):>8.3f} | {X:>6.3g} | {64*max(X,1):>8.4g} | {ET:>7.4g} | {CC:>8.4g}")
    pts = [(r["P"], max(max(r["cpu"][c], r["gpu"][c]) for c in coords)) for r in rs]
    f = fits(pts)
    print(f"  worst coordinate: linear d = {f['a']:.4f} P (d/P spread x{f['lin_spread']:.2f}, log-rms {f['r_lin']:.3f}); "
          f"sqrt d = {f['b']:.3f} sqrt(P) (spread x{f['sq_spread']:.2f}, log-rms {f['r_sq']:.3f}); "
          f"power d = {f['c']:.3g} P^{f['alpha']:.3f} (log-rms {f['r_pow']:.3f}); n = {f['n']}")
    for c in coords:
        for arm in ("cpu", "gpu"):
            pts = [(r["P"], r[arm][c]) for r in rs]
            f = fits(pts)
            print(f"  {arm} {c:>2}: linear {f['a']:.4f}/pass (spread x{f['lin_spread']:.2f}, log-rms {f['r_lin']:.3f}); sqrt {f['b']:.3f} "
                  f"(spread x{f['sq_spread']:.2f}, log-rms {f['r_sq']:.3f}); power P^{f['alpha']:.3f} (log-rms {f['r_pow']:.3f})")
    # the same at fixed turns (line length only) and fixed length (turns only)
    for t in sorted(set(r["turns"] for r in rs)):
        pts = [(r["P"], max(max(r["cpu"][c], r["gpu"][c]) for c in coords)) for r in rs if r["turns"] == t]
        if len(pts) >= 2:
            f = fits(pts)
            print(f"  at {t:>2} turns, over the lengths: power P^{f['alpha']:.3f}, linear spread x{f['lin_spread']:.2f}, sqrt spread x{f['sq_spread']:.2f}")
    for nc in sorted(set(r["cells"] for r in rs)):
        pts = [(r["P"], max(max(r["cpu"][c], r["gpu"][c]) for c in coords)) for r in rs if r["cells"] == nc]
        if len(pts) >= 2:
            f = fits(pts)
            print(f"  at {nc:>2} cells, over the turns: power P^{f['alpha']:.3f}, linear spread x{f['lin_spread']:.2f}, sqrt spread x{f['sq_spread']:.2f}")
