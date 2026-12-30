"""Compare complete timing and both beams on the original and final production runs."""
from pathlib import Path
from statistics import median
from ast import literal_eval
from collections import defaultdict
import runpy
D=Path(__file__).resolve().parent
reader=runpy.run_path(D/"pic_summary.py")
read=reader['rows']
regular=reader['regular']
regular.__globals__['rows']=lambda tag:read(tag+'-final')
print("production repeat")
regular()
a,b=map(read,('pic','pic-final'))
for mark in ('initial ','pic_pair_schedule ','solver_runtime ','cuda_pic_algorithm ','strong_strong_collision '):
    def matching(lines):
        return [x for x in lines if x.startswith(mark)]
    x,y=map(matching,[a,b])
    assert x==y and len(x)==3,mark
print('matched all initial hashes, collision, solver, schedule and CUDA receipts')
def lum(lines):
    return [literal_eval(s.split(' ',2)[2].split(' digest ')[0]) for s in lines if s.startswith('lum ')]
for j,(x,y) in enumerate(zip(lum(a),lum(b),strict=True)):
    assert len(x)==len(y)==15
    print('max relative luminosity deviation across runs',j,max(abs(i/k-1) for i,k in zip(x,y)))
def warm(lines):
    t=defaultdict(list)
    for s in lines:
        if not s.startswith('clock '):continue
        name=s[7:14]
        i,wall,bytes,g,c,m=literal_eval('('+s.split(',',1)[1].split(')',1)[0]+')')
        if i>1:t[name].append((bytes/60,1000*m))
    return t
for name in ('Float32','Float64'):
    def data(x):return list(map(median,zip(*warm(x)[name])))
    p,q=map(data,[a,b])
    print(name,'last four runs median B per turn and ms, old and new',p,q)
