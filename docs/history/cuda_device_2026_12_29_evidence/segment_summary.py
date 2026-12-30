"""Summarize each matched warm pair. Units are us and host bytes."""
import ast,sys,re
from collections import defaultdict
from pathlib import Path
from statistics import median
d=Path(__file__).resolve().parent
def ran(tag):
    assert (d/(tag+'.run')).read_text().splitlines()[-1]=='exit 0',tag
    return (d/(tag+'.tsv')).read_text().splitlines()
def fmt(vals):
    return '%.2f [%.2f,%.2f]'%(median(vals),min(vals),max(vals))
for arg in sys.argv[1:]:
    rows=ran(arg)
    windows=defaultdict(dict)
    sums=defaultdict(dict)
    print(arg,'setup: preflight and prepare incl preflight in us, B; launch: host submit, wait, event us and B; kernel sum/turn us')
    for s in rows:
        if s.startswith(('setup ','launch ','conversion ','kernels ')):
            label,k=s.split(' ')[:2]
            a=ast.literal_eval(s[s.index('['):])
            if label=='setup':
                clock,b,c,g=zip(*a)
                assert len(a)==11 and max(c)==0
                print(k,s.split(' ')[2],fmt([x/1000 for x in clock]),min(b),'GC',sum(g))
            if label=='conversion':
                print(k,'conversion raw and ready ns',*[round(sum(q),2) for q in zip(*a)])
            if label=='launch':
                u,v,w,b,c,g=zip(*a)
                assert len(a)==11
                print(k,label,fmt(u),fmt(v),fmt(w),min(b),'jit',sum(c),'gc',sum(g))
            if label=='kernels':
                n=int(s.split(' ')[2])
                assert len(a)==7*n
                print(k,label,n,fmt([sum(a[i:i+n]) for i in range(0,len(a),n)]))
        elif s.startswith('resources '):
            print(s.split()[1],s[s.index('['):])
        elif s.startswith('refresh '):print(s)
        elif s.startswith('digests '):
            _,name,k,j,h=s.split(' ',4)
            hashes=re.findall('[0-9a-f]{64}',h)
            assert len(hashes)==2
            sums[name,k][int(j)]=hashes
        elif s.startswith('window\t'):
            _,name,k,j,i,*values=s.split()
            if int(j)==0:continue
            x=windows[name,k]
            assert (int(i),int(j)) not in x
            x[int(i),int(j)]=list(map(float,values))
    assert sums.keys()==windows.keys() and len(sums)=={'placed':6,'grid':24,'nested':3}[arg.split('-')[0]]
    print('windows: static and live total us [min,max], min bytes, median paired % difference, slower pairs, median recorded turn us, total JIT and GC seconds')
    for key,data in windows.items():
        assert len(data)==14 and sums[key][0]==sums[key][7],key
        (u,a,j,g,_,p),(v,b,h,c,_,q)=[list(zip(*(data[i,r] for r in range(1,8)))) for i in (1,2)]
        ratios=[y/x for x,y in zip(u,v)]
        print(*key,fmt([x*1e6 for x in u]),fmt([x*1e6 for x in v]),int(min(a)),int(min(b)),round(100*(median(ratios)-1),2),sum(x>1 for x in ratios),round(median(p)*1e6,2),round(median(q)*1e6,2),sum(j+h),sum(g+c))
