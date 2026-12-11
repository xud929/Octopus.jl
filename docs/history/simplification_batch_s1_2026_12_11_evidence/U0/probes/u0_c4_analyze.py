#!/usr/bin/env python3
"""U0, C4: the survival check's threshold on FX1's grids, both directions, the `:exact` twin as control (tree 65d772b).
Reads c4_grids.tsv (u0_survival.jl). For each candidate threshold th and pass count t (1, 2, 3):
  MISSED: the check calls the drift-kick body alive (q_t <= th) and its beam (2000 particles, Float64 or Float32) loses a
          particle within t turns; split by whether the twin's beam dies too (the repeated element's own optics) or not
          (the integrator's loss).
  FALSE DEAD: the check calls it dead (q_t > th or lost) and its beam keeps every particle in both precisions.
The same for the twin read by its own check (the control). Usage: u0_c4_analyze.py <c4_grids.tsv>"""
import sys, math
rows = []
with open(sys.argv[1]) as f:
    hdr = None
    for line in f:
        if line.startswith("#"):
            continue
        p = line.rstrip("\n").split("\t")
        if hdr is None:
            hdr = p; continue
        if len(p) < len(hdr):
            continue
        r = dict(zip(hdr, p))
        fl = lambda s: [float("inf") if v == "inf" else float(v) for v in s.split(",")]
        r["a64"] = [int(v) for v in r["alive64"].split(",")]
        r["a32"] = [int(v) for v in r["alive32"].split(",")]
        r["e64"] = [int(v) for v in r["exact_alive64"].split(",")]
        r["qv"], r["q32v"], r["qev"] = fl(r["q"]), fl(r["q32"]), fl(r["q_exact"])
        rows.append(r)
N = 2000
print(f"# u0_c4_analyze.py {sys.argv[1]}: {len(rows)} grid instances (orders 2 and 4), 2000 particles per beam")
for order in ("2", "4"):
    R = [r for r in rows if r["order"] == order]
    for t in (1, 2, 3):
        dies = [r for r in R if r["a64"][t - 1] < N or (r["a32"][t - 1] >= 0 and r["a32"][t - 1] < N)]
        print(f"order {order}, t = {t}: {len(R)} instances, {len(dies)} whose beam (F64 or F32) loses a particle; "
              f"twin's beam loses one on {sum(1 for r in R if r['e64'][t-1] < N)}")
        print(f"   {'threshold':>9} | {'missed (twin lives)':>19} | {'missed (twin dies)':>18} | {'false dead':>10} | twin check: missed / false dead")
        for th in (0.01, 0.02, 0.05, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.8, 1.0, 1.5):
            ok = lambda q: q <= th
            missed_tl = [r for r in R if ok(r["qv"][t - 1]) and (r["a64"][t - 1] < N or 0 <= r["a32"][t - 1] < N) and r["e64"][t - 1] == N]
            missed_td = [r for r in R if ok(r["qv"][t - 1]) and (r["a64"][t - 1] < N or 0 <= r["a32"][t - 1] < N) and r["e64"][t - 1] < N]
            false_dead = [r for r in R if not ok(r["qv"][t - 1]) and r["a64"][t - 1] == N and (r["a32"][t - 1] in (N, -1))]
            tw_missed = [r for r in R if not math.isnan(r["qev"][t - 1]) and ok(r["qev"][t - 1]) and r["e64"][t - 1] < N]
            tw_fd = [r for r in R if not math.isnan(r["qev"][t - 1]) and not ok(r["qev"][t - 1]) and r["e64"][t - 1] == N]
            print(f"   {th:9.3g} | {len(missed_tl):19d} | {len(missed_td):18d} | {len(false_dead):10d} | {len(tw_missed)} / {len(tw_fd)}")
        # the separation: the largest q of a living beam and the smallest q of a dying one
        live = [r["qv"][t - 1] for r in R if r["a64"][t - 1] == N and r["a32"][t - 1] in (N, -1)]
        dead = [r["qv"][t - 1] for r in R if r["a64"][t - 1] < N or 0 <= r["a32"][t - 1] < N]
        lf = sorted(q for q in live if math.isfinite(q))
        df = sorted(q for q in dead)
        print(f"   living beams: {len(live)}, q finite on {len(lf)}, largest {lf[-1] if lf else float('nan'):.4g}, "
              f"99th pct {lf[int(0.99*(len(lf)-1))] if lf else float('nan'):.4g}; inf (a probe lost) on {len(live)-len(lf)}")
        print(f"   dying beams: {len(dead)}, smallest q {df[0] if df else float('nan'):.4g}, q inf on {sum(1 for q in dead if math.isinf(q))}; "
              f"the 10 smallest: {', '.join(f'{q:.3g}' for q in df[:10])}")
        sm = sorted((r for r in R if (r["a64"][t - 1] < N or 0 <= r["a32"][t - 1] < N)), key=lambda r: r["qv"][t - 1])[:5]
        for r in sm:
            print(f"      dying with small q: angle {r['angle']} nst {r['nst']} k1 {r['k1']} kfac {r['kfac']}: q {r['qv'][t-1]:.3g}, alive64 {r['a64']}, alive32 {r['a32']}, twin {r['e64']}, twin q {r['qev'][t-1]:.3g}")
        big = sorted((r for r in R if r["a64"][t - 1] == N and r["a32"][t - 1] in (N, -1) and math.isfinite(r["qv"][t - 1])), key=lambda r: -r["qv"][t - 1])[:5]
        for r in big:
            print(f"      living with large q: angle {r['angle']} nst {r['nst']} k1 {r['k1']} kfac {r['kfac']}: q {r['qv'][t-1]:.3g}, twin {r['e64']}")
