"""Read paired receipts. Times in us, bytes per call unless indicated."""
from pathlib import Path
from collections import defaultdict
import statistics as st, re
root=Path(__file__).resolve().parent
def rows(tag):
    return (root/(tag+".tsv")).read_text().splitlines()
def spread(x):
    return '%.3f [%.3f,%.3f]'%(st.median(x),min(x),max(x))
def read(tag):
    a=defaultdict(list)
    d=[]
    for row in rows(tag):
        if row.startswith('digest '):d.append(row)
        if not row.startswith('window\t'):continue
        _,T,n,w,k,j,i,elapsed,b,g,c,t=row.split('\t')
        if int(j)>0:
            a[int(n),int(w),int(k),int(i)].append((1e6*float(elapsed),int(b),1e6*float(t),float(c),float(g)))
    assert len(d)==6*2*3*8 and len(a)==6*2*3*2 and all(len(x)==7 for x in a.values())
    return a,d
old,od=read('before-limit')
new,nd=read('after-limit')
assert od==nd and old.keys()==new.keys()
print(len(nd),"paired final digests identical, 16 particles, Float64")
print('entries workers turns 1=fixed/2=program total_us[range] before:after, min_bytes before:after, turn_us before:after, new_time_change_pct, slower_pairs, JIT_s and GC_s both')
for k in sorted(old):
    (u,m,t,c,g),(v,b,s,d,h)=[list(zip(*x[k])) for x in (old,new)]
    print(*k,spread(u),spread(v),min(m),min(b),round(st.median(t),2),round(st.median(s),2),
          round(100*(st.median(v)/st.median(u)-1),2),sum(y>x for x,y in zip(u,v)),sum(c+d),round(sum(g+h),4))
print('refresh, bytes and median ns')
for tag in ('optics0','optics1','optics2','ring00','ring1'):
    rs=[x for x in rows(tag) if x.startswith('Float') and ' refresh' in x]
    assert len(rs)==(24 if tag.startswith('optics') else 4)
    assert [r for r in rows(tag) if r.startswith('receipt ')]==[r for r in rows('optics0' if tag.startswith('optics') else 'ring00') if r.startswith('receipt ')]
    for r in rs:
        s,b,t=r.split('\t')[:3]
        if tag in ('optics2','ring00','ring1'): assert float(b)==0
        print(tag,s,int(float(b)),round(float(t),2))
print('design, bytes, us, held bytes and ns')
for tag in ('design0','scratch0','design1'):
    d=defaultdict(list)
    for l in rows(tag):
        if l.startswith('Float'):
            T,m,n,*data=l.split('\t')
            d[T,m].append(list(map(float,data)))
    assert len(d)==4 and all(len(x)==32 for x in d.values())
    assert [r for r in rows(tag) if r.startswith('digest')]==[r for r in rows('design0') if r.startswith('digest')]
    for key,ls in d.items():
        b,t,j,g,c,q=zip(*ls)
        print(tag,*key,st.median(b),spread([v*1e6 for v in t]),max(c),st.median(q)*1e9,'compile',sum(j),'gc',sum(g))
