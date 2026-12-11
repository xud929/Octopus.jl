#!/usr/bin/env python3
"""U0, C3: the per-pass rule's need on its grid (tree 65d772b), from u0_kgrid.jl's TSVs. The need of a line, precision
and turn t: k = max over coordinates of d_c / (sqrt(P) max(envX_c, 1)), d_c and envX_c in ulps (of T) of the
element-boundary scale S_elem(t), P = specs x t; where envX was not run it is taken as 1 (the strict floor: an upper
bound on the need). A turn whose CPU beam lost particles is not judged (survival first). Usage: u0_c3_report.py tsv..."""
import sys, math, collections
import numpy as np


def eps(T, s):
    return float(np.spacing(np.float32(s))) if T == "Float32" else float(np.spacing(np.float64(s)))


data = collections.defaultdict(dict)   # (line, T, N, has_envx) -> t -> list of rows
for p in sys.argv[1:]:
    hdr = None
    for line in open(p):
        if line.startswith("#"):
            continue
        q = line.rstrip("\n").split("\t")
        if hdr is None:
            hdr = q; continue
        r = dict(zip(hdr, q))
        ex = r.get("envX", "nan")
        key = (r["line"], r["T"], int(r["N"]), ex != "nan")
        data[key].setdefault(int(r["t"]), []).append(r)
print(f"# u0_c3_report.py {' '.join(sys.argv[1:])} (tree 65d772b)")
need = {}
for key in sorted(data):
    line, T, N, hx = key
    for t, rows in sorted(data[key].items()):
        alive_ok = all(r["alive_cpu"] == str(N) for r in rows)
        best = (0.0, "-", 0.0, 1.0)
        bestg = 0.0
        for r in rows:
            S = float(r["S_elem"]); P = int(r["P"])
            e = eps(T, S)
            d = float(r["d_cpu"]) / e
            X = max(float(r["envX"]) / e, 1.0) if hx else 1.0
            k = d / (math.sqrt(P) * X)
            if k > best[0]:
                best = (k, r["c"], d, X)
            if r["d_gpu"] != "nan":
                bestg = max(bestg, float(r["d_gpu"]) / e / (math.sqrt(P) * X))
        need[key + (t,)] = (best, bestg, alive_ok, int(rows[0]["P"]))
for key in sorted(need):
    line, T, N, hx, t = key
    (k, c, d, X), kg, ok, P = need[key]
    print(f"{'ENVX' if hx else 'ENV1'} | {line:36s} | {T} | N {N} | t={t:2d} | P {P:5d} | need {k:6.3g} on {c} (d {d:.4g} ulps, envX {X:.3g})"
          f"{'' if kg == 0 else f' | CUDA {kg:.3g}'} | {'alive' if ok else 'BEAM LOST: not judged'} | C_A(P) {max(64, 16 * math.sqrt(P)):.0f}, d/(C_A max(envX,1)) {d / (max(64, 16 * math.sqrt(P)) * X):.3g}")
# summary: the worst need per precision and turn, with envX where run, else the floor
print("\nsummary: worst need per precision, turn and family (envX run where the ENVX rows exist; else envX taken as 1)")
best = {}
for key, v in need.items():
    line, T, N, hx, t = key
    (k, c, d, X), kg, ok, P = v
    if not ok:
        continue
    fam = "case L" if line.startswith("case L") else line
    # prefer the envX reading of a line where both exist
    lk = (line, T, N, t)
    if lk in best and best[lk][4] and not hx:
        continue
    best[lk] = (k, c, kg, P, hx, d, X)
for T in ("Float64", "Float32"):
    for t in (1, 3, 10, 20):
        rows = [(v[0], l, v) for (l, TT, N, tt), v in best.items() if TT == T and tt == t]
        if not rows:
            continue
        rows.sort(reverse=True)
        k, l, v = rows[0]
        print(f"  {T} t={t:2d}: worst need {k:.3g} ({l}, {v[1]}, envX {'run' if v[4] else '1'} {v[6]:.3g}, P {v[3]}); "
              f"next: " + "; ".join(f"{kk:.3g} {ll}" for kk, ll, _ in rows[1:4]))
