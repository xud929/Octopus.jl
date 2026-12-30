from pathlib import Path
from collections import defaultdict
from statistics import median
from ast import literal_eval
import sys,re
D=Path(__file__).resolve().parent
for tag in sys.argv[1:]:
    samples=defaultdict(dict)
    prep,convert,dev,ref={},{},{},{}
    for s in (D/(tag+'.tsv')).read_text().splitlines():
        if s.startswith('window\t'):
            _,label,k,j,i,wall,size,c,g,t,_=s.split()
            if int(j)>0:
                samples[label,int(k)][int(i),int(j)]=(1e6*float(wall),1e6*(float(wall)-float(t)),int(size),float(c),float(g))
        if s.startswith('setup ') and ' prepare ' in s:
            _,label,_,v=s.split(' ',3)
            prep[label]=median(z[0]/1e3 for z in literal_eval(v))
        if s.startswith('conversion '):
            _,label,v=s.split(' ',2)
            convert[label]=tuple(sum(q)/1e3 for q in zip(*literal_eval(v)))
        if s.startswith('kernels '):
            _,label,n,v=s.split(' ',3)
            x=literal_eval(v)
            n=int(n)
            dev[label]=median(sum(x[i:i+n]) for i in range(0,len(x),n))
        if s.startswith('refresh '):
            _,label,v=s.split(' ',2)
            ref[label]=literal_eval(v)[1]/1e3
    print('name turns wall [static/live us] outside recorded turns [us] paired change % slower pairs of seven kernel us [static/live] preparation us [static/live] raw/ready live conversion us refresh us and % of kernel, live prep % of wall')
    for (label,k),d in samples.items():
        assert len(d)==14
        (s,o,*_),(t,p,*_)= [list(zip(*(d[i,j] for j in range(1,8)))) for i in (1,2)]
        a,b=[label+'/'+str(i) for i in (1,2)]
        vals=(median(s),median(t),median(o),median(p),100*(median(y/x for x,y in zip(s,t))-1),sum(y>x for x,y in zip(s,t)),dev[a],dev[b],prep[a],prep[b],*convert[b],ref[b],100*ref[b]/dev[b],100*prep[b]/median(t))
        print(label,k,*[round(v,3) for v in vals])
