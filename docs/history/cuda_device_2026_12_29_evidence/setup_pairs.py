from collections import defaultdict
from pathlib import Path
from statistics import median
from sys import argv
D=Path(__file__).resolve().parent
tag=argv[1]
assert (D/(tag+'.run')).read_text().splitlines()[-1]=='exit 0'
timing=defaultdict(dict)
digests=defaultdict(list)
for s in (D/(tag+'.tsv')).read_text().splitlines():
    if s.startswith('digest '):
        _,label,k,j,arm,x=s.split()
        digests[label,k].append(x)
    if s.startswith('pair\t'):
        _,label,k,j,arm,*x=s.split()
        if int(j)>0:
            assert (j,arm) not in timing[label,k]
            timing[label,k][int(j),arm]=list(map(float,x))
assert len(timing)==36 and digests.keys()==timing.keys()
print('line/live turns old/new us [range], min bytes, change %, slower/12, combined jit + GC s')
for key,v in timing.items():
    assert len(v)==24 and len(digests[key])==4 and len(set(digests[key]))==1
    (a,b,c,d,_),(e,f,g,h,_)=[list(zip(*(v[j,q] for j in range(1,13)))) for q in ('false','true')]
    ratios=[y/x for x,y in zip(a,e)]
    def fmt(x):
        return '%.1f [%.1f,%.1f]'%(median(x),min(x),max(x))
    print(*key,fmt(a),fmt(e),int(min(b)),int(min(f)),round((median(ratios)-1)*100,2),sum(x>1 for x in ratios),round(sum(c+g),6),round(sum(d+h),6))
print('pairs with zero recorded compilation and GC in both calls, old and new medians us, paired percent and slower count')
for key,v in timing.items():
    pair=[(v[j,'false'],v[j,'true']) for j in range(1,13) if all(v[j,q][2]==v[j,q][3]==0 for q in ('false','true'))]
    if pair:
        print(*key,len(pair),round(median(a[0] for a,b in pair),2),round(median(b[0] for a,b in pair),2),
              round(100*(median(b[0]/a[0] for a,b in pair)-1),2),sum(b[0]>a[0] for a,b in pair))
    else:
        print(*key,0)
