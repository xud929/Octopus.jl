#!/usr/bin/env python3
"""U0, C2: R2-14's 35 instance-precisions (N/twins_join.out), at 1, 2 and 3 turns, both metrics, both arms, with envX
(tree 65d772b; census raw numbers from u0_run.jl U0_SET=c2). Per instance-precision and turn: each arm's distance from
exact on the coordinate where it is largest against its bound C_A(P) max(envX_c, 1), in TODAY's metric (scale at the turn
read) and the NEW one (element-boundary scale); the verdict per metric. Usage: u0_c2_report.py <N> tag"""
import sys, math
sys.path.insert(0, "/tmp/claude-octopus-sb1/U0/probes")
from u0_post import load, COORDS

N = int(sys.argv[1])
insts, rows, J = load(sys.argv[2:])
keys = sorted(k for k in J if k[2] == N and k[0].startswith("R2-14"))
print(f"# u0_c2_report.py {' '.join(sys.argv[1:])}: {len(keys)} instance-precisions (expected 35), N = {N}, tree 65d772b")
print("# per turn: TODAY cpu/gpu ulps (worst coordinate) / bound -> ratio; NEW the same; envX on that coordinate; G ratio (new)")
nB_new = 0; nB_today = 0; worst_new = (0, None); worst_today = (0, None)
for k in keys:
    inst = insts[k]
    cells = []
    bnew = False; btoday = False
    for t in sorted(J[k]):
        r = J[k][t]
        out = []
        for m in ("today", "new"):
            best = (0, None, None, None, None)
            for c in COORDS:
                q = r["per"][c]["q"][m]
                X = q["envX"] if not math.isnan(q["envX"]) else 1.0
                thr = r["CA"] * max(X, 1.0)
                for arm, d in (("cpu", q["dcpu"]), ("gpu", q["dgpu"])):
                    if not math.isnan(d) and d / thr > best[0]:
                        best = (d / thr, c, arm, d, X)
            ratio, c, arm, d, X = best
            if ratio > 1:
                if m == "new":
                    bnew = True
                else:
                    btoday = True
            if m == "new" and ratio > worst_new[0]:
                worst_new = (ratio, f"{k[0]} [{k[1]}] t={t} {arm} {c} {d:.4g} ulps, envX {X:.3g}")
            if m == "today" and ratio > worst_today[0]:
                worst_today = (ratio, f"{k[0]} [{k[1]}] t={t} {arm} {c} {d:.4g} ulps, envX {X:.3g}")
            cpu_w = max(r["per"][cc]["q"][m]["dcpu"] for cc in COORDS)
            gpu_w = max((r["per"][cc]["q"][m]["dgpu"] for cc in COORDS if not math.isnan(r["per"][cc]["q"][m]["dgpu"])), default=float("nan"))
            out.append(f"{m} cpu {cpu_w:.4g} gpu {gpu_w:.4g}, worst/bound {ratio:.3g} ({c} {arm}, envX {X:.3g}) {'B' if ratio > 1 else 'A'}")
        cells.append(f"t{t}: " + "; ".join(out) + f"; G {r['new']['gratio']:.3g}")
    nB_new += bnew; nB_today += btoday
    alive = inst["alive_cpu"]
    print(f"{k[0][len('R2-14 twin: '):]} [{k[1]}] alive {alive} | " + " | ".join(cells))
print(f"\nR2-14: {nB_new} of {len(keys)} B in the new metric at some turn 1..3 (worst {worst_new[0]:.3g} of the bound: {worst_new[1]}); "
      f"today's metric {nB_today} of {len(keys)} (worst {worst_today[0]:.3g}: {worst_today[1]})")
