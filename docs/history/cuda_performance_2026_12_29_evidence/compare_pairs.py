"""Compare the matched arm windows, grouped by size and plan."""
from collections import defaultdict
from statistics import median
import sys
data=defaultdict(dict)
for s in open(sys.argv[1]):
    if not s[:1].isdigit():continue
    n,w,live,N,k,j,i,t,b,g,c,turn=s.split()
    if j=='0':continue
    key=(n,w,live,N,k)
    assert (j,i) not in data[key]
    data[key][j,i]=(float(t)*1e6,int(b),float(g),float(c))
assert len(data)==24
print("entries workers live particles turns, uncached us [range] then cached, min bytes, % change paired, slower count, gc(s), compile(s)")
for key,values in data.items():
    assert len(values)==20
    (a,b,c,d),(x,y,z,u)=[list(zip(*(values[str(j),str(i)] for j in range(1,11)))) for i in (1,2)]
    fmt=lambda v:'%.1f [%.1f,%.1f]'%(median(v),min(v),max(v))
    print(*key,fmt(a),fmt(x),min(b),min(y),round(100*(median(q/p for p,q in zip(a,x))-1),2),sum(q>p for p,q in zip(a,x)),round(sum(c+z),4),sum(d+u))
