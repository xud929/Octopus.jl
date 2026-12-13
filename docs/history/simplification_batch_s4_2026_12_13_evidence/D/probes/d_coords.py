# python3 d_coords.py <out-file> [regex on label] [coords comma-separated] [--declared] [--top=N] [--key=dsc|d|cc|ratio]
# (unit D, 2026-12-13): the COORD lines of a d_read.jl output as a table, sorted by the key (default dsc, the worst
# d / max(envX, 1)), with the label, coordinate, d, envX, ratio, cc and envT; --declared keeps only coordinates a
# declaration bounds (exact).
import re, sys
f = sys.argv[1]
pat = re.compile(sys.argv[2]) if len(sys.argv) > 2 and sys.argv[2] else None
coords = set(sys.argv[3].split(',')) if len(sys.argv) > 3 and sys.argv[3] else None
declared = '--declared' in sys.argv
top = int(next((a[6:] for a in sys.argv if a.startswith('--top=')), '20'))
key = next((a[6:] for a in sys.argv if a.startswith('--key=')), 'dsc')
rows = []
for line in open(f):
    if not line.startswith('COORD'):
        continue
    m = re.match(r'COORD (\S+) (\d+) (.*) \| (\S+) (.*)$', line.rstrip())
    T, N, label, c, rest = m.groups()
    kv = dict(x.split('=', 1) for x in rest.split())
    if pat and not pat.search(label):
        continue
    if coords and c not in coords:
        continue
    if declared and kv['bounded'].split('/')[0] == '-':
        continue
    rows.append((float(kv[key]), label, c, kv))
rows.sort(key=lambda r: -r[0])
for v, label, c, kv in rows[:top]:
    print(f"{kv['dsc']:>9} d={kv['d']:>9} envX={kv['envX']:>7} ratio={kv['ratio']:>7} cc={kv['cc']:>7} envT={kv['envT']:>7} "
          f"t={kv['at']} bnd={kv['bounded']:>11} {c:>2} {label}")
