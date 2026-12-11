"""Join the tree's classes (newclass.tsv) with FX1's measurements: every measured instance must have been
GPU-measured alive at 10000 (else it is a measured class over an unmeasured or dead beam), within its bound,
and its regime's worst x 4 within the bound."""
import csv, math
from collections import defaultdict

surv = {}
for f in ('surv_o2', 'surv_o4', 'survm_o2', 'survm_o4'):
    for r in csv.DictReader(open(f'/tmp/claude-octopus-s9d/FX1/out/{f}.tsv'), delimiter='\t'):
        surv[(r['order'], r['angle'], r['nst'], r['k1'], r['kfac'])] = r
cc = defaultdict(lambda: {'Float64': None, 'Float32': None, 'alive': True})
for f in ('cc_o2', 'cc_o4', 'cc_m'):
    for line in open(f'/tmp/claude-octopus-s9d/FX1/out/{f}.tsv'):
        c = line.rstrip('\n').split('\t')
        if len(c) < 14:
            continue
        k = (c[0], c[1], c[2], c[3], c[4]); T = c[6]; n = int(c[7]); w = float(c[9])
        d = cc[k]
        d[T] = max(d[T] or 0.0, w)
        if int(c[13]) < n:
            d['alive'] = False
regime_worst = defaultdict(lambda: (0.0, None, None))
problems = defaultdict(list)
counts = defaultdict(int)
for r in csv.DictReader(open('/tmp/claude-octopus-s9d/FX1/out/newclass.tsv'), delimiter='\t'):
    if r['measured'] != 'true' or r['route'] != 'drift_kick':
        continue
    k = (r['order'], r['angle'], r['nst'], r['k1'], r['kfac'])
    s = surv[k]
    T = r['T']
    dk = r['regime'].startswith('a drift-kick body')
    curved = r['regime'].startswith('a curved frame')
    counts[(r['order'], T, r['regime'][:30])] += 1
    alive2000 = int(s['alive64']) == 2000 and int(s['alive32']) == 2000
    m = cc.get(k)
    if not alive2000:
        problems['measured but dead (2000, CPU)'].append((k, T, r['regime'][:40]))
        continue
    if m is None or m[T] is None:
        problems['measured but not GPU-measured'].append((k, T, r['route'], r['regime'][:40], s['dep_px'][:6]))
        continue
    if not m['alive']:
        problems['measured but dead at some count'].append((k, T))
    b = int(r['bound'])
    if m[T] > b:
        problems['VIOLATION'].append((k, T, m[T], b))
    key = (r['order'], T, r['regime'][:40])
    if m[T] > regime_worst[key][0]:
        regime_worst[key] = (m[T], b, k)
for k, v in sorted(counts.items()):
    print('measured', k, v)
for k, (w, b, inst) in sorted(regime_worst.items()):
    print('regime worst', k, w, 'bound', b, 'x4 ok' if 4 * w <= b else 'X4 SHORT', inst)
for k, v in problems.items():
    print(k, len(v))
    for x in v[:12]:
        print('   ', x)
