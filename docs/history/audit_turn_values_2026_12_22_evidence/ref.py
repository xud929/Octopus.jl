# U6 independent reference: a programmed ring tracked in PHYSICAL variables
# (x, Px, y, Py in eV, E in eV, tau = -c*dt in m against the design clock), 40 digits.
# Written from first principles before the package's generator script was opened.
import sys, json
from mpmath import mp, mpf, sqrt, cos, sin, pi
mp.dps = 40
C = mpf(299792458)
def beta_of(E, m): return sqrt((E-m)*(E+m))/E
def P_of(E, m): return sqrt((E-m)*(E+m))
def run(cfg):
    m, q = mpf(cfg['m']), mpf(cfg['q'])
    E0 = mpf(cfg['E0']); ring = cfg['ring']; turns = cfg['turns']
    # per-turn voltage/phase: element fields may be lists over turns
    def val(x, n): return mpf(x[n]) if isinstance(x, list) else mpf(x)
    Ls = [mpf(e.get('L', 0)) for e in ring]
    s = mpf(0); centres = []; stations = []
    for e, L in zip(ring, Ls):
        if e['t'] in ('rf', 'acc'): centres.append(s+L/2)
        if e['t'] == 'acc': stations.append(s+L/2)
        s += L
    circ = s; tail = circ-centres[-1]
    # design energies
    E = [E0]; design = []
    for n in range(turns):
        loc = [E[-1]]
        for e in ring:
            if e['t'] == 'acc':
                loc.append(loc[-1] + q*val(e['V'], n)*cos(val(e['phi'], n)))
        design.append(loc); E.append(loc[-1])
    parts = [list(map(mpf, p)) for p in cfg['parts']]
    out = []
    state = []
    for x, px, y, py, z, d in parts:
        P0 = P_of(E0, m); P = P0*(1+d); En = sqrt(P*P+m*m); b = P/En
        tau = (z + tail*(b/beta_of(E0, m)-1))/b
        state.append([x, px*P0, y, py*P0, tau, En])
    rows = []
    for n in range(turns):
        loc = design[n]
        cT = mpf(0); prev = mpf(0)
        for i, sc in enumerate(stations):
            cT += (sc-prev)/beta_of(loc[i], m); prev = sc
        cT += (circ-prev)/beta_of(loc[-1], m)
        for st in state:
            i = 0; pathex = mpf(0); tauc = None
            def drift(L):
                nonlocal pathex
                if L == 0: return
                P = P_of(st[5], m); pz = sqrt(P*P-st[1]**2-st[3]**2)
                st[0] += L*st[1]/pz; st[2] += L*st[3]/pz
                l = L*P/pz
                pathex += l-L
                st[4] += L/beta_of(loc[i], m) - l/(P/st[5])
            for e, L in zip(ring, Ls):
                t = e['t']; Pref = P_of(loc[i], m)
                if t == 'drift': drift(L)
                elif t == 'corr':
                    st[1] += val(e['h'], n)*Pref; st[3] += val(e['v'], n)*Pref
                elif t == 'quad':
                    k = val(e['k1l'], n)
                    st[1] -= k*st[0]*Pref; st[3] += k*st[2]*Pref
                elif t == 'rf':
                    drift(L/2)
                    k = 2*pi*mpf(e['h'])/cT if 'h' in e else 2*pi*mpf(e['f'])/C
                    st[5] += q*val(e['V'], n)*sin(k*st[4]+val(e['phi'], n))
                    pathex = mpf(0); tauc = st[4]
                    drift(L/2)
                elif t == 'acc':
                    drift(L/2)
                    k = 2*pi*mpf(e['f'])/C
                    st[5] += q*val(e['V'], n)*cos(k*st[4]+val(e['phi'], n))
                    i += 1; pathex = mpf(0); tauc = st[4]
                    drift(L/2)
            assert i == len(stations)
            Pn = P_of(loc[-1], m); P = P_of(st[5], m); b = P/st[5]
            z = b*tauc - pathex
            rows.append([n]+[st[0], st[1]/Pn, st[2], st[3]/Pn, z, P/Pn-1])
    return E, rows
if __name__ == '__main__':
    cfgs = json.load(open(sys.argv[1]))
    for name, cfg in cfgs.items():
        E, rows = run(cfg)
        with open(f'{sys.argv[2]}/{name}.ref.tsv', 'w') as f:
            f.write('\t'.join(mp.nstr(e, 25) for e in E)+'\n')
            for r in rows: f.write(str(r[0])+'\t'+'\t'.join(mp.nstr(v, 25) for v in r[1:])+'\n')
        print(name, 'E0..EN', mp.nstr(E[0], 12), mp.nstr(E[-1], 12))
