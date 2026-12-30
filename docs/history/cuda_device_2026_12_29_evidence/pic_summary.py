from pathlib import Path
from statistics import median
from ast import literal_eval
from collections import defaultdict
import re,sys
folder=Path(__file__).resolve().parent
def span(z):return '%.4g [%.4g, %.4g]'%(median(z),min(z),max(z))
def rows(tag):
    assert (folder/(tag+'.run')).read_text().splitlines()[-1]=='exit 0'
    return (folder/(tag+'.tsv')).read_text().splitlines()
def regular():
    ts=defaultdict(list)
    lines=rows('pic')
    inputs=[]
    for s in lines:
        if s.startswith('initial '):inputs.append(s.split(' ',2)[-1])
        elif s.startswith('clock '):
            typ=s[7:14]
            i,t,b,g,c,u=literal_eval('('+s.split(',',1)[1].split(')',1)[0]+')')
            line=literal_eval(s.split(') [',1)[1].join(['[','']))
            assert len(line)==60 and median(line[19:])==u and i==len(ts[typ])+1
            ts[typ].append((1000*u,b/60,1000*g/60,c,t))
        elif s.startswith(('comparison repeat ','comparison Float64 ')):
            pairs=literal_eval(s.split('rms) ')[1])
            assert len(pairs)==2 and all(len(x)==6 for x in pairs)
            print(s.split()[1],"peak relative rms each beam",*(max(v[1] for v in a) for a in pairs))
        elif s.startswith(('repeat lum','Float64 lum')):print(s)
    assert len(inputs)==3 and len(set(inputs))==1 and all(len(ts[x])==5 for x in ('Float32','Float64'))
    for typ,group in ts.items():
        t,b,g,c,w=zip(*group)
        print(typ,'turn ms',span(t),'B/turn',span(b),'GC ms/turn',span(g),'compile sec',span(c),'60-turn s',span(w))
    traces=[list(map(float,re.findall(r'= (\d+\.\d+)',s))) for s in lines if s.startswith('profile ms/turn')]
    assert len(traces)==4
    print('Full traces, ms/turn, omit first, medians and ranges for span, busy, idle, API overlap and non-API gaps')
    print(*(span(v) for v in zip(*traces[1:])))
    print('Window times (native with matched warmup) wall, GC ms/turn')
    for s in lines:
        if s.startswith("no trace "):
            i,t,b,g,c=literal_eval(s.split(' ',2)[2])
            print(i,1000*t/5,1000*g/5,b/5,c)
def gaps():
    lines=rows('gaps')
    v=defaultdict(list)
    w=defaultdict(list)
    for s in lines:
        if s.startswith('timeline '):
            i,disabled=literal_eval(s.split(')')[0][9:].replace('true','True').replace('false','False')+')')
            if i>0:v[disabled].append(literal_eval(s.split('gaps>=5ms ')[1]))
        elif s.startswith('window\t'):
            _,i,trace,off,t,g,b,c,x,h1,h2=s.split('\t')
            assert len(x.split(','))==5 and len(h1)==len(h2)==64
            if int(i)>0:w[trace,off].append((float(t),float(g),float(b),float(c)))
    assert len(v)==2 and len(w)==4 and all(len(z)==4 for z in list(v.values())+list(w.values()))
    for k,group in w.items():
        print('trace, GC disabled',k,'time and gc ms/turn, bytes/turn, JIT s',*(span(q) for q in zip(*group)))
    for k,group in v.items():
        print('device trace, GC disabled',k,'span busy idle long gaps ms/turn',*(span(q) for q in zip(*group)))
regular()
if "gaps" in sys.argv:gaps()
