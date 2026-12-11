#!/usr/bin/env python3
"""U0, C4 detail (tree 65d772b): on FX1's grids (c4_grids.tsv), the instances dying with a finite probe reading (the
check's possible misses), the twins' own, and missed / false dead per threshold for the drift-kick body and for the
`:exact` twin read by its own check, both orders, 1..3 passes. Usage: u0_c4_detail.py <c4_grids.tsv>"""
import sys, math
rows = []; hdr = None
for line in open(sys.argv[1]):
    if line.startswith('#'): continue
    q = line.rstrip('\n').split('\t')
    if hdr is None: hdr = q; continue
    r = dict(zip(hdr, q))
    fl = lambda s: [float('inf') if v == 'inf' else float(v) for v in s.split(',')]
    r['a64'] = [int(v) for v in r['alive64'].split(',')]; r['a32'] = [int(v) for v in r['alive32'].split(',')]; r['e64'] = [int(v) for v in r['exact_alive64'].split(',')]
    r['qv'], r['q32v'], r['qev'] = fl(r['q']), fl(r['q32']), fl(r['q_exact'])
    rows.append(r)
N = 2000
print(f"# u0_c4_detail.py {sys.argv[1]}: {len(rows)} grid instances")
print("the `:exact` twin dying within t with a finite check reading (its first such t):")
for r in rows:
    for t in (1, 2, 3):
        if r['e64'][t-1] < N and math.isfinite(r['qev'][t-1]):
            print(f"  order {r['order']} angle {r['angle']} nst {r['nst']} k1 {r['k1']} kfac {r['kfac']} t={t}: twin q {r['qev'][t-1]:.3g}, twin alive {r['e64']}, dk alive {r['a64']}, dk q {r['qv'][t-1]:.3g}")
            break
print("the drift-kick body dying within t with a finite check reading:")
for r in rows:
    for t in (1, 2, 3):
        dies = r['a64'][t-1] < N or 0 <= r['a32'][t-1] < N
        if dies and math.isfinite(r['qv'][t-1]):
            print(f"  order {r['order']} angle {r['angle']} nst {r['nst']} k1 {r['k1']} kfac {r['kfac']} t={t}: q {r['qv'][t-1]:.3g} (q32 {r['q32v'][t-1]:.3g}), alive64 {r['a64']} alive32 {r['a32']}, twin {r['e64']} twin q {r['qev'][t-1]:.3g}")
            break
print("missed / false dead per threshold (dk body: beam F64 or F32; twin: its own beam, its own check); 'loss only' = a lost probe alone:")
for th in (0.1, 0.2, 0.25, 0.29, 0.3, 0.4, 0.5, 0.8, 0.9, 0.95, 0.99, 'loss only'):
    cells = []
    for o in ('2', '4'):
        for t in (1, 2, 3):
            R = [r for r in rows if r['order'] == o]
            ok = (lambda q: math.isfinite(q)) if th == 'loss only' else (lambda q, th=th: q <= th)
            fd = sum(1 for r in R if not ok(r['qv'][t-1]) and r['a64'][t-1] == N and r['a32'][t-1] in (N, -1))
            mi = sum(1 for r in R if ok(r['qv'][t-1]) and (r['a64'][t-1] < N or 0 <= r['a32'][t-1] < N))
            tmi = sum(1 for r in R if not math.isnan(r['qev'][t-1]) and ok(r['qev'][t-1]) and r['e64'][t-1] < N)
            tfd = sum(1 for r in R if not math.isnan(r['qev'][t-1]) and not ok(r['qev'][t-1]) and r['e64'][t-1] == N)
            cells.append(f"o{o} t{t} {mi}/{fd} tw {tmi}/{tfd}")
    print(f"  {th}: " + "; ".join(cells))
