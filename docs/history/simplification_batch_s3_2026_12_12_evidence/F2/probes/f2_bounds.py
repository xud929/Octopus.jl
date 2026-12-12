# python3 -I f2_bounds.py <f2_read declared outputs>... (unit F2, 2026-12-12): every declaration's bounds against the
# census's rule on the tree the outputs were read on (the note's section 4.1: the worst at every turn up to the row's,
# over the instances inside the guard, both arms, both N, times four, rounded up to a power of two), per cause and per
# coordinate. A reading of coordinate c of an instance counts for a cause that names c; where two causes of one
# instance name c (a merge), the reading is listed as shared and must be within the larger of their bounds (the merge
# bounds c by the larger, `_declared_exact(d, T, c)`). Per cause and precision: its own worst (instances where it alone
# names the coordinate), the shared worst, the rule's bound from its own worst, and the bound the tree states; flags
# LOOSE (stated above the rule) and SHORT (stated below the rule).
import math, re, sys

def pow2up(x):
    return 0 if x <= 0 else 2 ** math.ceil(math.log2(x))

causes = {}   # (T, regime) -> dict(coords, exact, cc, own_d, own_cc, shared_d, shared_cc, n)
for path in sys.argv[1:]:
    label = None
    inst_causes = []
    for line in open(path):
        m = re.match(r'^(ok  |RED ) (.*?)\s+\d+ turns\s+[\d.]+ s declared: (.*)$', line)
        if m:
            label = m.group(2).strip(); inst_causes = []
            continue
        m = re.match(r'^\s+CAUSE \[(.*)\] coords \((.*?)\) exact \((\S+), (\S+)\) cpu-cuda \((\S+), (\S+)\)$', line)
        if m:
            coords = [c.strip().lstrip(':') for c in m.group(2).split(',') if c.strip()]
            inst_causes.append(dict(regime=m.group(1), coords=coords, exact=(m.group(3), m.group(4)), cc=(m.group(5), m.group(6))))
            continue
        m = re.match(r'^COORD (\S+) (\d+) (.*) \| (\S+) d=(\S+) at=(\d+) ratio=(\S+) cc=(\S+) bounded=(\S+)$', line)
        if m and inst_causes:
            T, N, c, d, cc = m.group(1), m.group(2), m.group(4), float(m.group(5)), float(m.group(8))
            naming = [k for k in inst_causes if c in k['coords']]
            k_i = 0 if T == 'Float64' else 1
            for k in naming:
                g = causes.setdefault((T, k['regime']), dict(coords=k['coords'], exact=k['exact'][k_i], cc=k['cc'][k_i],
                                                             own_d=(0.0, ''), own_cc=(0.0, ''), shared_d=(0.0, ''), shared_cc=(0.0, ''), n=set()))
                g['n'].add(label)
                key = 'own' if len(naming) == 1 else 'shared'
                if d > g[key + '_d'][0]:
                    g[key + '_d'] = (d, f'{label} N{N} {c}')
                if cc > g[key + '_cc'][0]:
                    g[key + '_cc'] = (cc, f'{label} N{N} {c}')

print('# T | cause | instances | own worst from exact (where) -> rule | stated exact | shared worst | own worst CPU-CUDA -> rule | stated CPU-CUDA')
for (T, regime), g in sorted(causes.items()):
    flags = []
    rd = pow2up(4 * g['own_d'][0]); rc = pow2up(4 * g['own_cc'][0])
    if g['exact'] != 'nothing':
        e = int(g['exact'])
        if e > rd: flags.append(f'LOOSE exact x{e // max(rd, 1)}')
        if e < rd: flags.append('SHORT exact')
        if e < g['shared_d'][0]: flags.append('SHARED beyond exact')
    if g['cc'] != 'nothing':
        c = int(g['cc'])
        if c > rc: flags.append(f'LOOSE cpu-cuda x{c // max(rc, 1)}')
        if c < rc: flags.append('SHORT cpu-cuda')
    print(f"{T} | {regime[:100]} | {len(g['n'])} | {g['own_d'][0]:.4g} ({g['own_d'][1]}) -> {rd} | {g['exact']} | "
          f"{g['shared_d'][0]:.4g} ({g['shared_d'][1]}) | {g['own_cc'][0]:.4g} ({g['own_cc'][1]}) -> {rc} | {g['cc']} | {' '.join(flags)}")
