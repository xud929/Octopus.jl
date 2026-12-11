from analyze import *
import csv
from collections import defaultdict


def loadm(order):
    """The coarse grid and the mismatch grid of one order, merged."""
    rs = load(order)
    surv = {}
    for r in csv.DictReader(open(f'/tmp/claude-octopus-s9d/FX1/out/survm_o{order}.tsv'), delimiter='\t'):
        surv[(r['angle'], r['nst'], r['k1'], r['kfac'])] = r
    lines = [l for l in open('/tmp/claude-octopus-s9d/FX1/out/cc_m.tsv') if l.startswith(f'{order}\t')]
    inst = defaultdict(lambda: {'Float64': 0.0, 'Float32': 0.0, 'alive10k': True, 'lost': 0, 'wk': {}})
    for line in lines:
        f = line.rstrip('\n').split('\t')
        key = (f[1], f[2], f[3], f[4]); T = f[6]; n = int(f[7]); w = float(f[9]); alive = int(f[13])
        d = inst[key]
        if w > d[T]:
            d[T] = w; d['wk'][T] = (f[10], f[11], n)
        if alive < n:
            d['alive10k'] = False
        d['lost'] += int(f[12])
    for key, d in inst.items():
        s = surv[key]
        rs.append(dict(angle=float(key[0]), nst=int(key[1]), k1=float(key[2]), kfac=float(key[3]), w64=d['Float64'],
                       w32=d['Float32'], alive=d['alive10k'], lost=d['lost'], q=float(s['q']), sf=float(s['sf']),
                       ts=float(s['turnstep']), dx=float(s['dep_x']), dp=float(s['dep_px']), bound=s['bound64'], wk=d['wk']))
    return rs


if __name__ == '__main__':
    for o in (2, 4):
        rs = loadm(o)
        ins = lambda r: r['q'] <= 0.25 and r['sf'] <= 1.0 and r['angle'] <= 1.2
        print('ORDER', o, len(rs), 'dead10k', sum(not r['alive'] for r in rs))
        for kf in sorted(set(r['kfac'] for r in rs)):
            s = [r for r in rs if ins(r) and r['kfac'] == kf and r['k1'] != 0]
            s32 = [r for r in s if r['angle'] < 1.2]
            if s:
                m = max(s, key=lambda r: max(r['w64'], r['w32'] if r['angle'] < 1.2 else 0))
                print('  kfac %-6s n=%4d grad worst64 %8.1f worst32(pass<1.2) %8.1f maxdep %.3g  at %s' % (
                    kf, len(s), max(r['w64'] for r in s), max(r['w32'] for r in s32), max(r['dp'] for r in s), fmt(m)[:60]))
