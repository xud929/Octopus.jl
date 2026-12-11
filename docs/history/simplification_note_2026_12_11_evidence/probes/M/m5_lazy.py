#!/usr/bin/env python3
# M5, eager against lazy envelopes (the coordinator's addition): joins m5_gate_cost.jl's times with m5_counts.jl's
# CPU-CUDA and distance-from-exact, per (instance, precision, N, turns).
#   eager = CPU arm + CUDA arm + 8 envT (CPU, T) + one 256-bit run + 8 envX (256-bit)
#   lazy  = CPU arm + CUDA arm + one 256-bit run + [CPU-CUDA > 32] 8 envT + [distance from exact > C_A = 64] 8 envX
# All warm (the compile, first calls, is listed apart: the CPU and CUDA arms' compile is the class testset's today,
# the 256-bit compile is new). envX's 8 runs are measured at N = 400 and the class's turns; elsewhere estimated as
# 8 x the warm 256-bit run (the estimate is checked against the measured ones and its ratio printed).
# Usage: m5_lazy.py <m5_gate_cost.tsv> <m5_counts.tsv>
import sys, math
from collections import defaultdict

def read(path):
    with open(path) as f:
        hdr = f.readline().rstrip("\n").split("\t")
        return [dict(zip(hdr, l.rstrip("\n").split("\t"))) for l in f]

def num(s):
    try:
        v = float(s)
        return None if math.isnan(v) else v
    except (TypeError, ValueError):
        return None

times = read(sys.argv[1]); counts = read(sys.argv[2])
key = lambda r: (r["label"], r["T"], r["N"], r["turns"])
cmap = {key(r): r for r in counts}
ratios = []
for r in times:
    b, e = num(r["t_big"]), num(r["t_envX"])
    if b and e and b > 0.002:
        ratios.append(e / (8 * b))
if ratios:
    ratios.sort()
    print(f"envX estimate check: measured 8 envX runs / (8 x one warm 256-bit run) at N = 400, class turns: median {ratios[len(ratios)//2]:.2f}, "
          f"range {ratios[0]:.2f} to {ratios[-1]:.2f} over {len(ratios)} rows with a 256-bit run above 2 ms")

agg = defaultdict(lambda: defaultdict(float))
missing = 0
for r in times:
    c = cmap.get(key(r))
    if c is None:
        missing += 1
        continue
    tk = "1" if r["turns"] == "1" else "class"
    if r["turns"] == r["class_turns"] and r["turns"] == "1":
        tk = "1 (= class)"
    g = agg[(r["group"], r["T"], int(r["N"]), tk)]
    cpu, gpu, envT, big, envX = (num(r[k]) or 0.0 for k in ("t_cpu", "t_gpu", "t_envT", "t_big", "t_envX"))
    has_ref = num(r["t_big"]) is not None
    if has_ref and num(r["t_envX"]) is None:
        envX = 8 * (num(r["t_big"]) or 0.0)
    cc, d = num(c["cc_worst"]), num(c["d_worst"])
    g["n"] += 1
    g["ref"] += 1 if has_ref else 0
    g["cc32"] += 1 if (cc is not None and cc > 32) else 0
    g["d64"] += 1 if (d is not None and d > 64) else 0
    g["eager"] += cpu + gpu + envT + big + envX
    g["lazy"] += cpu + gpu + big + (envT if (cc is not None and cc > 32) else 0.0) + (envX if (d is not None and d > 64) else 0.0)
    g["arms"] += cpu + gpu
    g["envT"] += envT; g["big"] += big; g["envX"] += envX
print(f"rows without counts (not joined): {missing}")
print("\n| set | T | N | turns | instances | with a 256-bit route | CPU-CUDA > 32 | from exact > 64 | CPU + CUDA arms (s) | 8 envT (s) | one 256-bit (s) | 8 envX (s) | EAGER (s) | LAZY (s) |")
print("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
for k in sorted(agg, key=lambda k: (k[0], k[1], k[2], k[3])):
    g = agg[k]
    print(f"| {k[0]} | {k[1]} | {k[2]} | {k[3]} | {int(g['n'])} | {int(g['ref'])} | {int(g['cc32'])} | {int(g['d64'])} | {g['arms']:.2f} | "
          f"{g['envT']:.2f} | {g['big']:.2f} | {g['envX']:.2f} | {g['eager']:.2f} | {g['lazy']:.2f} |")
print("\nthe instances that trigger (both sets, every N and turn count):")
trig = defaultdict(list)
for c in counts:
    cc, d = num(c["cc_worst"]), num(c["d_worst"])
    if (cc is not None and cc > 32) or (d is not None and d > 64):
        trig[(c["label"], c["T"])].append(f"N{c['N']}/t{c['turns']}: cc {cc if cc is None else round(cc, 1)} {c['cc_coord']}, d {d if d is None else round(d, 1)} {c['d_coord']}")
for k in sorted(trig):
    print(f"  {k[0]} [{k[1]}]: " + "; ".join(trig[k]))
noroute = sorted(set((c["label"], c["T"], c["note"][:100]) for c in counts if c["note"]))
print(f"\nrows with no 256-bit route or an error in the counts: {len(noroute)}")
for n in noroute:
    print("  ", " | ".join(n))
