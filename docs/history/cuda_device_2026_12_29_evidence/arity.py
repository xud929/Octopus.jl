from pathlib import Path
from collections import defaultdict
from statistics import median
import sys
D=Path(__file__).resolve().parent
tag=sys.argv[1]
assert (D/(tag+'.run')).read_text().splitlines()[-1]=='exit 0'
data=defaultdict(list)
lines=(D/(tag+'.tsv')).read_text().splitlines()
assert len(set(l for l in lines if l.startswith('initial ')))==1
for l in lines:
    if l.startswith(('stage ','change ')):print(l)
    if l.startswith('price\t'):
        _,s,typ,j,t,b,g,c,x,h1,h2=l.split('\t')
        assert len(h1)==len(h2)==64 and typ==('true' if s in ('2','3') else 'false')
        if j=='0':continue
        tv=list(map(float,x.split(',')))
        assert len(tv)==5 and int(j)==len(data[s])+1
        data[s].append([float(t),float(b),float(g),float(c),1000*median(tv)])
assert len(data)==4 and all(len(v)==6 for v in data.values())
for a,b in [('1','2'),('4','3'),('14','23')]:
    for key in (a,b):
        g=sum((data[k] for k in key),[])
        print(key,'wall ms B GC ms compile s turn ms',*[("%.6g [%.6g,%.6g]"%(median(x),min(x),max(x))) for x in zip(*g)])
