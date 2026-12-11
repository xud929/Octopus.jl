#!/usr/bin/env python3
"""U0: the declared list (the note's section 4.1 `DeclaredClass` rule) from the census (tree 65d772b, N = 2000).
For each candidate regime (u0_declared_map.py: its inside and outside instances by label regex, its guard, its todo
rows), per precision T:
  - the coordinates it bounds: those where an inside instance fails X (d_c > C_A(P) max(envX_c, 1), either arm) or G
    (cc_c > 32 max(envT_c, 1)) at some judged turn, new metric;
  - exact_bound: 2^ceil(log2(4 x the worst d_c over its inside instances, both arms, every turn up to its turns, on the
    bounded coordinates)), or `nothing` where every inside instance passes X in T;
  - cpu_cuda_bound: the same rule over cc_c, or `nothing` where every inside instance passes G in T;
  - the witness: the inside instance farthest beyond C_A(P) max(envX, 1) on a bounded coordinate (X's reading);
  - the outside instances' readings (they must pass G and X: the guard's other side).
Verdict per regime and precision: "B" (declare), "A" (no declaration needed), or "C" (envX > 1024).
Usage: u0_declared.py tag1 [tag2 ...]"""
import sys, math, re, collections
sys.path.insert(0, "/tmp/claude-octopus-sb1/U0/probes")
from u0_post import load, COORDS
from u0_declared_map import REGIMES

insts, rows, J = load(sys.argv[1:])
keys = list(J)   # every particle count loaded (2000 and 400): the bounds hold at each


def pow2ceil(v):
    return 0 if v <= 0 else int(2 ** math.ceil(math.log2(v)))


def match(regexes, T):
    out = []
    for k in keys:
        if k[1] != T:
            continue
        if any(re.search(rx, k[0]) for rx in regexes):
            out.append(k)
    return sorted(out)


print(f"# u0_declared.py {' '.join(sys.argv[1:])} (tree 65d772b, N = 2000, the new metric, C_A(P) = max(64, 16 sqrt(P)))")
for R in REGIMES:
    print(f"\n== {R['name']}\n   guard: {R['guard']}\n   todo: {R['todo']}")
    for T in ("Float64", "Float32"):
        if T not in R.get("precisions", ("Float64", "Float32")):
            continue
        ins = match(R["inside"], T)
        outs = match(R.get("outside", []), T)
        if not ins:
            print(f"   {T}: no inside instance measured"); continue
        bounded_x, bounded_g = set(), set()
        x_fail = g_fail = False
        worst_x = (0.0, None); maxC = 0.0
        for k in ins:
            for t, r in J[k].items():
                for c in COORDS:
                    q = r["per"][c]["q"]["new"]
                    X = q["envX"] if not math.isnan(q["envX"]) else 1.0
                    maxC = max(maxC, X)
                    thr = r["CA"] * max(X, 1.0)
                    for arm in ("dcpu", "dgpu"):
                        if not math.isnan(q[arm]) and q[arm] > thr:
                            bounded_x.add(c); x_fail = True
                            if q[arm] / thr > worst_x[0]:
                                worst_x = (q[arm] / thr, f"{k[0]} (N {k[2]}) t={t} {arm[1:]} {c} {q[arm]:.4g} ulps, envX {X:.3g}, C_A(P) {r['CA']:.0f}")
                    ET = q["envT"] if not math.isnan(q["envT"]) else 1.0
                    if not math.isnan(q["cc"]) and q["cc"] > 32 * max(ET, 1.0):
                        bounded_g.add(c); g_fail = True
        bounded = bounded_x | bounded_g
        dmax = ccmax = 0.0
        per_t = collections.defaultdict(lambda: [0.0, 0.0])
        for k in ins:
            for t, r in J[k].items():
                for c in bounded:
                    q = r["per"][c]["q"]["new"]
                    for arm in ("dcpu", "dgpu"):
                        if not math.isnan(q[arm]):
                            dmax = max(dmax, q[arm]); per_t[t][0] = max(per_t[t][0], q[arm])
                    if not math.isnan(q["cc"]):
                        ccmax = max(ccmax, q["cc"]); per_t[t][1] = max(per_t[t][1], q["cc"])
        eb = pow2ceil(4 * dmax) if x_fail else None
        cb = pow2ceil(4 * ccmax) if g_fail else None
        verdict = "C" if maxC > 1024 else ("B" if (x_fail or g_fail) else "A")
        print(f"   {T}: {verdict} | inside {len(ins)}: " + "; ".join(k[0] for k in ins))
        print(f"      bounds coordinates {sorted(bounded) or '-'} (X fails on {sorted(bounded_x) or '-'}, G on {sorted(bounded_g) or '-'}); "
              f"worst d {dmax:.4g}, worst cc {ccmax:.4g} ulps -> exact_bound {eb}, cpu_cuda_bound {cb}; per turn (d, cc): "
              + ", ".join(f"t{t} ({v[0]:.4g}, {v[1]:.4g})" for t, v in sorted(per_t.items())))
        print(f"      witness: {worst_x[1] or '-'} ({worst_x[0]:.3g} of C_A(P) max(envX,1)); envX at most {maxC:.3g}")
        for k in ins:
            cells = []
            for t, r in sorted(J[k].items()):
                cells.append(f"t{t} X {r['new']['xratio']:.3g} {r['new']['xc']} G {r['new']['gratio']:.3g} {r['new']['gc']}")
            print(f"      in : {k[0]} (N {k[2]}) [{insts[k]['ref_ok'] == 'true' and 'verified' or 'UNVERIFIED'}] " + "; ".join(cells))
        for k in outs:
            cells = []
            for t, r in sorted(J[k].items()):
                cells.append(f"t{t} {r['new']['cat']} X {r['new']['xratio']:.3g} {r['new']['xc']} G {r['new']['gratio']:.3g}")
            print(f"      out: {k[0]} (N {k[2]}) " + "; ".join(cells))
