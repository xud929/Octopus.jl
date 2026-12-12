# python3 -I f2_summary.py <f2_read output>... (unit F2, 2026-12-12): one line per instance of f2_read.jl's outputs: the
# verdict, the worst ratio over the coordinates of either arm's distance from exact to C_A(P) max(envX, 1) (above 1: a B),
# its coordinate, the worst distance from exact (ulps of the element-boundary scale) and CPU against CUDA, and the
# declaration (its first 60 characters), with N and T.
import re, sys

for path in sys.argv[1:]:
    rows = {}
    head = {}
    order = []
    for line in open(path):
        m = re.match(r'^(ok  |RED ) (.*?)\s+(\d+) turns\s+[\d.]+ s declared: (.*)$', line)
        if m:
            label = m.group(2).strip()
            head[label] = (m.group(1).strip(), m.group(3), m.group(4))
            order.append(label)
            continue
        m = re.match(r'^COORD (\S+) (\d+) (.*) \| (\S+) d=(\S+) at=(\d+) ratio=(\S+) cc=(\S+) bounded=(\S+)$', line)
        if m:
            T, N, label, c = m.group(1), m.group(2), m.group(3).strip(), m.group(4)
            rows.setdefault(label, []).append((c, float(m.group(5)), float(m.group(7)), float(m.group(8)), m.group(9), T, N))
    print(f'## {path}')
    for label in order:
        cs = rows.get(label, [])
        if not cs:
            continue
        worst = max(cs, key=lambda r: r[2])
        dmax = max(cs, key=lambda r: r[1])
        ccmax = max(cs, key=lambda r: r[3])
        verdict, turns, decl = head[label]
        bounded = ','.join(f'{r[0]}:{r[4]}' for r in cs if r[4] != '-')
        print(f'{verdict:3} {cs[0][5]} N{cs[0][6]} {label[:84]:84} t{turns} ratio {worst[2]:8.3g} ({worst[0]:2}) d {dmax[1]:8.4g} ({dmax[0]:2}) '
              f'cc {ccmax[3]:7.3g} ({ccmax[0]:2}) | {decl[:60]}{" | " + bounded if bounded else ""}')
