#!/usr/bin/env python3
# Measures nothing new: re-reads unit M's M5 timings (m5_gate_cost.tsv) and triggers (m5_counts.tsv) to price the
# suite reader's lazy form when an instance under a declared class skips both envelopes (its declaration's two bounds
# are judged directly, section 4.1 of the note), at the class's turns, per N:
#   lazy (M's)         = arms + one 256-bit + [CPU-CUDA > 32] 8 envT + [distance > 64] 8 envX
#   strong declared    = the same, but the strong-beam rows whose distance exceeds 64 skip both envelopes
#   every B declared   = every row whose distance exceeds 64 skips both envelopes (a lower bound: no C row, every
#                        other trigger declared)
# envX where M did not measure it: 8 x the warm 256-bit run (M's estimate, median ratio 1.00 at N = 400).
# Rows with no 256-bit time (M3's seams not installed in M5) count their arms only, as in M's m5_lazy.py.
# Run: python3 -I /tmp/claude-octopus-sn/N/probes/m5_declared_cost.py /tmp/claude-octopus-sn/M/out/m5_gate_cost.tsv \
#        /tmp/claude-octopus-sn/M/out/m5_counts.tsv
import sys, math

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
cmap = {(r["label"], r["T"], r["N"], r["turns"]): r for r in counts}
is_strong = lambda lab: ("strong beam" in lab) or ("strong_beam" in lab)
for N in ("400", "2000"):
    tot = {"lazy": 0.0, "strong": 0.0, "everyB": 0.0}
    strong_rows = 0; b_rows = 0
    for r in times:
        if r["N"] != N or r["turns"] != r["class_turns"]:
            continue
        c = cmap.get((r["label"], r["T"], r["N"], r["turns"]))
        arms = (num(r["t_cpu"]) or 0.0) + (num(r["t_gpu"]) or 0.0)
        big = num(r["t_big"]) or 0.0
        envT = num(r["t_envT"]) or 0.0
        envX = num(r["t_envX"])
        if envX is None:
            envX = 8 * big
        cc = num(c["cc_worst"]) if c else None
        d = num(c["d_worst"]) if c else None
        trigT = cc is not None and cc > 32
        trigX = d is not None and d > 64 and big > 0
        lazy = arms + big + (envT if trigT else 0.0) + (envX if trigX else 0.0)
        tot["lazy"] += lazy
        if trigX and is_strong(r["label"]):
            tot["strong"] += arms + big; strong_rows += 1
        else:
            tot["strong"] += lazy
        if trigX:
            tot["everyB"] += arms + big; b_rows += 1
        else:
            tot["everyB"] += lazy
    print(f"N = {N}, class turns, both sets and precisions: lazy {tot['lazy']:.1f} s; with the {strong_rows} strong-beam rows "
          f"beyond 64 declared {tot['strong']:.1f} s; with all {b_rows} rows beyond 64 declared {tot['everyB']:.1f} s")
