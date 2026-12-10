import sys, re, statistics as st
rows = {}
cur = None
for ln in open(sys.argv[1]):
    m = re.match(r'PAIR (\d+) (base|new) (\S+) (\S+) (\S+) (\d+) (\d+) (\d+)\s*(\S*)', ln)
    if m:
        cur = (int(m.group(1)), m.group(2), m.group(3), m.group(4), m.group(5), m.group(9) or 'f64'); continue
    m = re.search(r'per-turn min (\S+) median (\S+)', ln)
    if m and cur:
        rows[cur] = (float(m.group(1)), float(m.group(2)))
cfgs = sorted(set(k[2:] for k in rows))
for c in cfgs:
    pairs = sorted(set(k[0] for k in rows if k[2:] == c))
    rat = []; b = []; n = []
    for p in pairs:
        kb, kn = (p, 'base') + c, (p, 'new') + c
        if kb in rows and kn in rows:
            b.append(rows[kb][0]); n.append(rows[kn][0]); rat.append(rows[kn][0] / rows[kb][0])
    if not rat: continue
    print(f"{c[0]:5s} {c[1]:6s} {c[2]:5s} {c[3]:4s} pairs {len(rat)}  base min-of-reps per turn: median {st.median(b):.4g} s [{min(b):.4g}, {max(b):.4g}]  new: median {st.median(n):.4g} s [{min(n):.4g}, {max(n):.4g}]  ratio new/base per pair: median {st.median(rat):.3f} [{min(rat):.3f}, {max(rat):.3f}]  ({', '.join(f'{r:.3f}' for r in rat)})")
