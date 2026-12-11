#!/usr/bin/env python3
# M5: the ten most expensive instance-precisions under the eager and the lazy rule (warm runs, 4 threads pinned 0-3), and
# the strong beams' share. eager = CPU + CUDA arms + 8 envT + one 256-bit + 8 envX (measured at N = 400, class turns;
# 8 x the 256-bit run elsewhere); lazy = envT only where CPU-CUDA > 32, envX only where the distance from exact > 64.
# Usage: m5_top10.py <m5_gate_cost.tsv> <m5_counts.tsv>
import math, sys

def read(p):
    f = open(p)
    h = f.readline().rstrip('\n').split('\t')
    return [dict(zip(h, l.rstrip('\n').split('\t'))) for l in f]

def num(s):
    try:
        v = float(s)
        return None if math.isnan(v) else v
    except (TypeError, ValueError):
        return None

T = read(sys.argv[1])
C = {(r['label'], r['T'], r['N'], r['turns']): r for r in read(sys.argv[2])}
for N in ('400', '2000'):
    rows = []
    for r in T:
        if r['N'] != N or r['turns'] != r['class_turns']:
            continue
        c = C[(r['label'], r['T'], r['N'], r['turns'])]
        cpu, gpu, eT, b = (num(r[k]) or 0.0 for k in ('t_cpu', 't_gpu', 't_envT', 't_big'))
        eX = num(r['t_envX'])
        eX = eX if eX is not None else 8 * b
        cc, d = num(c['cc_worst']), num(c['d_worst'])
        eager = cpu + gpu + eT + b + eX
        lazy = cpu + gpu + b + (eT if cc and cc > 32 else 0) + (eX if d and d > 64 else 0)
        rows.append((eager, lazy, r['label'], r['T'], r['group'], b, cc, d))
    print(f"\n== N = {N}, the class's turns: top 10 by eager ==")
    for e, l, lab, TT, g, b, cc, d in sorted(rows, reverse=True)[:10]:
        print(f"  eager {e:8.2f} s, lazy {l:8.2f} s, one 256-bit {b:6.2f} s, CPU-CUDA {cc}, d {d}: {lab} [{TT}] ({g})")
    sb = [x for x in rows if 'strong' in x[2] or 'composed' in x[2]]
    print(f"  strong-beam rows (the composed line included): {len(sb)} of {len(rows)}; their eager {sum(x[0] for x in sb):.1f} "
          f"of {sum(x[0] for x in rows):.1f} s; their lazy {sum(x[1] for x in sb):.1f} of {sum(x[1] for x in rows):.1f} s")
