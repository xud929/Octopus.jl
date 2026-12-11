import csv, math, sys
from collections import defaultdict


def load(order, ccfile=None):
    surv = {}
    for r in csv.DictReader(open(f'/tmp/claude-octopus-s9d/FX1/out/surv_o{order}.tsv'), delimiter='\t'):
        surv[(r['angle'], r['nst'], r['k1'], r['kfac'])] = r
    inst = defaultdict(lambda: {'Float64': 0.0, 'Float32': 0.0, 'alive10k': True, 'lost': 0, 'wk': {}})
    for line in open(ccfile or f'/tmp/claude-octopus-s9d/FX1/out/cc_o{order}.tsv'):
        f = line.rstrip('\n').split('\t')
        if len(f) < 14 or f[0] == 'ERR':
            continue
        key = (f[1], f[2], f[3], f[4])
        T = f[6]; n = int(f[7]); w = float(f[9]); alive = int(f[13])
        d = inst[key]
        if w > d[T]:
            d[T] = w; d['wk'][T] = (f[10], f[11], n)
        if alive < n:
            d['alive10k'] = False
        d['lost'] += int(f[12])
    out = []
    for key, d in inst.items():
        s = surv[key]
        out.append(dict(angle=float(key[0]), nst=int(key[1]), k1=float(key[2]), kfac=float(key[3]), w64=d['Float64'],
                        w32=d['Float32'], alive=d['alive10k'], lost=d['lost'], q=float(s['q']), sf=float(s['sf']),
                        ts=float(s['turnstep']), dx=float(s['dep_x']), dp=float(s['dep_px']), bound=s['bound64'], wk=d['wk']))
    return out


def fmt(r):
    return (f"a{r['angle']} nst{r['nst']} k1 {r['k1']} kf {r['kfac']} | w64 {r['w64']} w32 {r['w32']} alive {r['alive']} lost {r['lost']}"
            f" | q {r['q']:.3g} sf {r['sf']:.3g} ts {r['ts']:.3g} dep {r['dx']:.3g}/{r['dp']:.3g} {r['wk']}")
