#!/usr/bin/env python3
# M5 summary: totals of the generic rule's pieces per set (registered kinds' class points, regime rows), precision,
# particle count and turn count, from m5_gate_cost.jl's TSV; the compile (first-call) costs separately; the ten most
# expensive instances. Usage: m5_summary.py <tsv>
import sys
from collections import defaultdict

rows = []
with open(sys.argv[1]) as f:
    hdr = f.readline().rstrip("\n").split("\t")
    for line in f:
        v = line.rstrip("\n").split("\t")
        d = dict(zip(hdr, v))
        for k in ("t_cpu_cold", "t_cpu", "t_envT", "t_gpu_cold", "t_gpu", "t_big_cold", "t_big", "t_envX"):
            d[k] = None if d.get(k, "-") in ("-", "", None) else float(d[k])
        d["N"] = int(d["N"]); d["turns"] = int(d["turns"]); d["class_turns"] = int(d["class_turns"])
        rows.append(d)

def z(x):
    return 0.0 if x is None else x

print(f"rows: {len(rows)}; instances x precisions: {len(set((r['label'], r['T']) for r in rows))}")
noroute = sorted(set((r['label'], r['T'], r['note'][:90]) for r in rows if r['note']))
print(f"rows with a note (no 256-bit route or an error): {len(noroute)}")
for n in noroute:
    print("   ", " | ".join(n))

print("\n== totals per set, precision, N, turns (seconds; warm runs; 'turns = class' is the class's own count) ==")
print(f"{'set':<7} {'T':<8} {'N':>5} {'turns':>6} | {'n':>4} | {'CPU arm':>8} {'8 envT':>8} {'CUDA arm':>8} {'256-bit':>8} | {'rule adds (envT+256)':>20} | {'+ CUDA arm':>10} | {'8 envX (N=400, class turns)':>27}")
groups = defaultdict(list)
for r in rows:
    tk = "1" if r["turns"] == 1 and r["class_turns"] != 1 else ("class" if r["turns"] == r["class_turns"] else str(r["turns"]))
    groups[(r["group"], r["T"], r["N"], tk)].append(r)
    if r["turns"] == 1 and r["class_turns"] == 1:
        groups[(r["group"], r["T"], r["N"], "1")].append(r)
for key in sorted(groups, key=lambda k: (k[0], k[1], k[2], k[3])):
    rs = groups[key]
    s = lambda k: sum(z(r[k]) for r in rs)
    envx = sum(z(r["t_envX"]) for r in rs)
    print(f"{key[0]:<7} {key[1]:<8} {key[2]:>5} {key[3]:>6} | {len(rs):>4} | {s('t_cpu'):8.2f} {s('t_envT'):8.2f} {s('t_gpu'):8.2f} {s('t_big'):8.2f} | "
          f"{s('t_envT') + s('t_big'):20.2f} | {s('t_envT') + s('t_big') + s('t_gpu'):10.2f} | {envx:27.2f}")

print("\n== first calls (compile included), once per instance and precision ==")
for g in ("kind", "regime"):
    for T in ("Float64", "Float32"):
        rs = [r for r in rows if r["group"] == g and r["T"] == T]
        s = lambda k: sum(z(r[k]) for r in rs)
        print(f"{g:<7} {T:<8}: CPU arm {s('t_cpu_cold'):8.1f} s, CUDA arm {s('t_gpu_cold'):8.1f} s, 256-bit run {s('t_big_cold'):8.1f} s")

print("\n== the gate's form: per instance and precision at N = 2000, the class's turns: the rule's pieces (envT + one 256-bit run, warm) "
      "plus the 256-bit compile (its first call minus a warm run) ==")
tot = defaultdict(float)
per = []
for r in rows:
    if r["N"] != 2000 or r["turns"] != r["class_turns"]:
        continue
    first = [q for q in rows if q["label"] == r["label"] and q["T"] == r["T"] and q["t_big_cold"] is not None]
    compile_big = (first[0]["t_big_cold"] - (first[0]["t_big"] or 0.0)) if first else 0.0
    cost = z(r["t_envT"]) + z(r["t_big"]) + max(compile_big, 0.0)
    tot[(r["group"], r["T"])] += cost
    per.append((cost, r["label"], r["T"], z(r["t_envT"]), z(r["t_big"]), compile_big, z(r["t_gpu"])))
for k in sorted(tot):
    print(f"  {k[0]:<7} {k[1]:<8}: {tot[k]:8.1f} s")
print(f"  all: {sum(tot.values()):.1f} s")
print("\n== the ten most expensive instance-precisions at N = 2000, the class's turns (envT + 256-bit warm + 256-bit compile) ==")
for c, l, T, e, b, cb, g in sorted(per, reverse=True)[:10]:
    print(f"  {c:8.2f} s  {l} [{T}]: envT {e:.2f}, 256-bit {b:.2f}, its compile {cb:.2f}, CUDA arm {g:.3f}")
print("\n== the same at N = 400 ==")
per4 = []
for r in rows:
    if r["N"] != 400 or r["turns"] != r["class_turns"]:
        continue
    per4.append((z(r["t_envT"]) + z(r["t_big"]), r["label"], r["T"]))
print(f"  total (envT + 256-bit warm): {sum(p[0] for p in per4):.1f} s")
for c, l, T in sorted(per4, reverse=True)[:10]:
    print(f"  {c:8.2f} s  {l} [{T}]")
