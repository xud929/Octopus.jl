import json, sys, random
sys.path.insert(0, sys.argv[1])
import ref
from mpmath import mp
random.seed(6)
MP, ME = 938.27208816e6, 0.51099895e6
def parts(n, sx, sp, sz, sd):
    out = [[0.]*6]
    out += [[0,0,0,0,sz,0],[0,0,0,0,0,sd],[0,0,0,0,-sz,sd]]
    for _ in range(n):
        out.append([random.gauss(0,sx),random.gauss(0,sp),random.gauss(0,sx),random.gauss(0,sp),random.gauss(0,sz),random.gauss(0,sd)])
    return out
d = lambda L: dict(t='drift', L=L)
co = lambda h, v: dict(t='corr', h=h, v=v)
q = lambda k: dict(t='quad', k1l=k)
rf = lambda V, phi, L=0., **k: dict(t='rf', V=V, phi=phi, L=L, **k)
acc = lambda V, phi, f, L=0.: dict(t='acc', V=V, phi=phi, f=f, L=L)
cases = {}
cases['proton'] = dict(m=MP, q=1., E0=2.5e9, turns=6, parts=parts(8,1e-3,3e-4,.2,1e-3), ring=[
  d(3.), co(1e-4,-2e-4), q(.05), acc([60e6,61e6,62e6,63e6,64e6,65e6], .3, 2e7, .8), d(5.), co(2e-4,1e-4), rf(2e6,.4,.5,h=3), q(-.05), d(2.),
  acc(40e6,[-.5,-.4,-.3,-.2,-.1,.1],1.1e7), co(-1e-4,5e-5), d(4.), rf(1e6,-.3,f=1.3e7), d(7.)])
cases['electron'] = dict(m=ME, q=-1., E0=5e6, turns=6, parts=parts(8,1e-3,3e-4,.02,2e-3), ring=[
  d(1.), acc(-4e5,.2,8e7,.3), d(2.), co(1e-4,2e-4), rf(3e4,.7,h=2), d(1.5), acc(1.5e5,-.6,5e7), q(.1), d(3.)])
cases['gold'] = dict(m=183.4329e9, q=79., E0=197*3.85e9, turns=6, parts=parts(8,2e-3,5e-4,.5,1e-3), ring=[
  acc(3e7,1.1,9e6), d(50.), co(1e-4,0.), rf(5e6,-.2,h=12), d(30.), acc(-1e7,.3,9e6), d(20.)])
cases['decel'] = dict(m=MP, q=1., E0=MP+120e6, turns=6, parts=parts(8,1e-3,3e-4,.05,2e-3), ring=[
  d(2.), acc(-6e6,.35,1.5e7,.4), d(3.), co(3e-4,-1e-4), rf(4e5,1.2,.3,h=2), d(3.), acc(-9e6,-.45,1.2e7), d(6.)])
cases['nearrest'] = dict(m=MP, q=1., E0=MP+2e6, turns=6, parts=parts(8,1e-3,3e-4,.005,2e-3), ring=[
  d(.5), acc(3e5,.35,1.5e7), d(.4), co(3e-4,-1e-4), rf(4e4,1.2,h=2), d(.3), acc(2e5,-.45,1.2e7,.2), d(.7)])
cases['oneend'] = dict(m=MP, q=1., E0=3e9, turns=6, parts=parts(8,1e-3,3e-4,.2,1e-3), ring=[
  d(10.), co(1e-4,0.), rf(1e6,0.,h=1), d(10.), acc(1e8,.6,2e7)])
json.dump(cases, open(sys.argv[2]+'/cases.json','w'))
def jl(x):
    if isinstance(x, dict): return '('+', '.join(f'{k}={jl(v)}' for k,v in x.items())+',)'
    if isinstance(x, list): return '['+', '.join(jl(v) for v in x)+']'
    if isinstance(x, str): return ':'+x
    return repr(x)
with open(sys.argv[2]+'/cases.jl','w') as f:
    f.write('const CASES = [\n')
    for k,c in cases.items():
        E,rows = ref.run(c)
        c2 = dict(c); c2['name']=k; c2['E']=[float(e) for e in E]
        f.write(jl(c2)+',\n')
        with open(f'{sys.argv[2]}/{k}.ref.tsv','w') as g:
            for r in rows: g.write(str(r[0])+'\t'+'\t'.join(mp.nstr(v,25) for v in r[1:])+'\n')
    f.write(']\n')
