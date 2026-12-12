# python3 -I rv2_bounds.py <reread_Float64_n2000.out> <reread_Float32_n2000.out> <suite log F64> <suite log F32>
# (reviewer RV2, 2026-12-12, a copy of the first pass's rv_bounds.py, reviewer RV): the declared classes' bounds against the census's rule on this tree. For every declared
# instance of the set read by `rv_reread.jl` at N = 2000 (CPU and CUDA arms) and by the suite's two rounding files at
# N = 400 (their DECLARED lines), grouped by the declaration (a merged declaration is a group of its own), the worst
# distance of either arm from exact and the worst CPU against CUDA over the declaration's coordinates at every turn
# up to 3, the instance that reads it, the bound the rule gives (the worst times four, rounded up to a power of two),
# and the declared bound. A declared bound above the rule's is flagged LOOSE (by the factor), below it BREACH-RISK.
import math, re, sys

def pow2up(x):
    return 0 if x <= 0 else 2 ** math.ceil(math.log2(x))

groups = {}  # (T, regime) -> dict

def add(T, regime, label, N, d, cc, exact_bound, cc_bound):
    g = groups.setdefault((T, regime), dict(d=0.0, d_at='', cc=0.0, cc_at='', exact=exact_bound, ccb=cc_bound, n=set()))
    g['n'].add(label)
    if d > g['d']:
        g['d'], g['d_at'] = d, f'{label} N {N}'
    if cc > g['cc']:
        g['cc'], g['cc_at'] = cc, f'{label} N {N}'

for path, T in ((sys.argv[1], 'Float64'), (sys.argv[2], 'Float32')):
    label = None
    regime = None
    for line in open(path):
        m = re.match(r'^(ok  |RED ) (.*?)\s+\d+ turns\s', line)
        if m:
            label = m.group(2).strip()
            continue
        m = re.match(r'^\s+DECLARED \[(.*)\] coords', line)
        if m:
            regime = m.group(1)
            continue
        m = re.match(r'^\s+DECLARED worst d ([\d.e+-]+) .*against exact bound (\S+); worst cc ([\d.e+-]+) .*against CPU-CUDA bound (\S+)', line)
        if m:
            add(T, regime, label, 2000, float(m.group(1)), float(m.group(3)), m.group(2), m.group(4))

for path, T in ((sys.argv[3], 'Float64'), (sys.argv[4], 'Float32')):
    label = None
    regime = None
    for line in open(path):
        m = re.match(r'^  (.{70}) (Float64|Float32) \d+ turns .*\[declared: (.*)\]', line)
        if m:
            label, regime = m.group(1).strip(), m.group(3)
            continue
        m = re.match(r'^\s+DECLARED worst \(from exact, CPU-CUDA\) in ulps of the element-boundary scale: (.*); bounds exact (\S+), CPU-CUDA (\S+)', line)
        if m and regime is not None:
            pairs = re.findall(r't\d+ \(([\d.e+-]+), ([\d.e+-]+)\)', m.group(1))
            d = max(float(a) for a, b in pairs)
            cc = max(float(b) for a, b in pairs)
            add(T, regime, label, 400, d, cc, m.group(2), m.group(3))
            regime = None

print('# T | declaration | instances | worst from exact (instance, N) -> rule | declared exact | worst CPU-CUDA (instance, N) -> rule | declared CPU-CUDA')
for (T, regime), g in sorted(groups.items()):
    rd, rc = pow2up(4 * g['d']), pow2up(4 * g['cc'])
    flag = ''
    if g['exact'] not in ('nothing', '?'):
        e = int(g['exact'])
        if e > rd:
            flag += f' LOOSE exact x{e // rd if rd else 0}'
        elif e < rd:
            flag += ' BREACH-RISK exact'
    if g['ccb'] not in ('nothing', '?'):
        c = int(g['ccb'])
        if c > rc:
            flag += f' LOOSE cpu-cuda x{c // rc if rc else 0}'
        elif c < rc:
            flag += ' BREACH-RISK cpu-cuda'
    print(f"{T} | {regime[:110]} | {len(g['n'])} | {g['d']:.4g} ({g['d_at']}) -> {rd} | {g['exact']} | {g['cc']:.4g} ({g['cc_at']}) -> {rc} | {g['ccb']}{flag}")
