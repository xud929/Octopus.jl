# distances between runs: within the base, within the patch, across. Reads phys-base and phys-new.
import struct, itertools, glob, os, sys, statistics as st, array, math
S = os.path.dirname(os.path.abspath(__file__))
def load(p):
    a = array.array('d'); a.frombytes(open(p, 'rb').read()); return a[:15], a[15:21], [a[21 + 40000*k: 21 + 40000*(k+1)] for k in range(12)]
def dist(a, b):
    l = max(abs(x / y - 1) for x, y in zip(a[0], b[0])); e = max(abs(x / y - 1) for x, y in zip(a[1], b[1]))
    c = [math.sqrt(sum((x - y)**2 for x, y in zip(u, v)) / sum(y * y for y in v)) for u, v in zip(a[2], b[2])]
    return l, e, max(c[:6]), max(c[6:])
for T in ('Float32', 'Float64'):
    R = {t: [load(p) for p in sorted(glob.glob(f"{S}/phys-{t}/{T}-*.bin"))] for t in ('base', 'new')}
    if not R['base'] or not R['new']: continue
    W = {'base-base': [dist(a, b) for a, b in itertools.combinations(R['base'], 2)], 'new-new': [dist(a, b) for a, b in itertools.combinations(R['new'], 2)],
         'new-base': [dist(a, b) for a in R['new'] for b in R['base']]}
    print(T, 'runs', len(R['base']), len(R['new']))
    for k, v in W.items(): print(f"  {k:10s} n={len(v):2d}  " + '  '.join(f"{n} {st.median(x):.2e} [{min(x):.2e},{max(x):.2e}]" for n, x in zip(('lum', 'emit', 'beam1', 'beam2'), zip(*v))))
    # shift of the mean of the luminosity of each turn against its standard error; the same for each emittance
    def tval(f):
        out = []
        for i in range(len(f(R['base'][0]))):
            a = [f(r)[i] for r in R['base']]; b = [f(r)[i] for r in R['new']]; m = st.mean(a)
            s = math.sqrt(st.variance(a) / len(a) + st.variance(b) / len(b)); out.append(((st.mean(b) - m) / m, (st.mean(b) - m) / s if s else 0.0))
        return out
    for n, f in (('luminosity by turn', lambda r: r[0]), ('emittances', lambda r: r[1])):
        t = tval(f); print(f"  {n}: largest mean shift {max(abs(x[0]) for x in t):.2e}, t values " + ' '.join(f"{x[1]:.1f}" for x in t))
