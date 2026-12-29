from pathlib import Path
from statistics import median
from collections import defaultdict
R=Path(__file__).resolve().parent
def read(tag):
    records=defaultdict(list)
    digests=[]
    for l in (R/(tag+".tsv")).read_text().splitlines():
        if l.startswith("digest "):digests.append(l)
        if not l.startswith("Float"):continue
        t,n,w,k,j,i,time,b,g,c,mid=l.split()
        if j=='0':continue
        records[t,int(n),int(w),int(k),int(i)].append((float(time)*1e6,int(b),float(g),float(c)))
    assert len(digests)==24 and len(records)==48 and all(len(r)==9 for r in records.values())
    return records,digests
a,x=read('small0')
b,y=read('small2')
assert x==y and a.keys()==b.keys()
print('24 matched endpoint digests. T n w turns arm 1=fixed,2=program, us [min,max] both; min bytes both; wall ratio; summed GC and compile')
def spread(u):return "%.2f [%.2f,%.2f]"%(median(u),min(u),max(u))
for k in sorted(a):
    (s,m,g,c),(p,r,h,d)=[tuple(zip(*v[k])) for v in (a,b)]
    print(*k,spread(s),spread(p),min(m),min(r),round(median(p)/median(s),3),round(sum(g+h),4),sum(c+d))
