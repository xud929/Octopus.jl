from pathlib import Path
from collections import defaultdict
from statistics import median
from sys import argv
D=Path(__file__).resolve().parent
tag=argv[1]
assert (D/(tag+'.run')).read_text().splitlines()[-1]=='exit 0'
data=defaultdict(dict)
starts=set()
for s in (D/(tag+'.tsv')).read_text().splitlines():
    if s.startswith('initial '):starts.add(s)
    if s.startswith(('submit 6 ','change ')):print(s)
    if s.startswith('arm\t'):
        _,j,i,t,b,g,c,z,h,k=s.split('\t')
        if int(j)==0:continue
        assert len(h)==len(k)==64 and len(z.split(','))==5
        assert j not in data[i]
        data[i][j]=[float(x) for x in (t,b,g,c)]
assert len(starts)==1 and len(data)==4 and all(len(t)==6 for t in data.values())
for i,q in sorted(data.items()):
    ratio=[t[0]/data['1'][j][0] for j,t in q.items()]
    span=lambda x:"%.6g [%.6g,%.6g]"%(median(x),min(x),max(x))
    print(i,"per turn ms, bytes, GC ms and compile s per call",*[span(v) for v in zip(*q.values())],
          "paired %",round((median(ratio)-1)*100,2),sum(x<1 for x in ratio),"/6 faster")
