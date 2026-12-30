from pathlib import Path
import csv,re
from statistics import median
from collections import defaultdict
D=Path(__file__).resolve().parent
def survey(tag):
    rows=csv.DictReader((l for l in (D/(tag+'-data.tsv')).read_text().splitlines() if not l.startswith('#')),delimiter='\t')
    return {r['label']:r for r in rows}
def fused(tag):
    assert (D/(tag+'.run')).read_text().splitlines()[-1]=='exit 0',tag
    data=defaultdict(dict)
    prep={}
    lines=(D/(tag+'.tsv')).read_text().splitlines()
    for s in lines:
        if s.startswith('prepared '):
            key=s[9:].split(' cut=')[0],str(2 if 'cut=true' in s else 1)
            assert key not in prep
            prep[key]=s.split(' digest ')[-1],s.split('(threads = ')[1].split(' new compiled')[0]
        if s.startswith('cost\t'):
            _,label,j,i,wall,b,g,c,t,times=s.split('\t')
            if j=='0':continue
            assert float(t)==median(map(float,times.split(',')))
            data[label,i][j]=[float(wall),int(b),float(g),float(c),float(t)*1e3]
    assert len(prep)==14 and prep.keys()==data.keys() and all(len(t)==7 for t in data.values())
    return prep,data,[s for s in lines if s.startswith(('actual ','max_abs '))]
old,new=survey('surveyA'),survey('surveyB')
assert len(old)==3 and old.keys()==new.keys()
for k in old:
    assert all(old[k][i]==new[k][i] for i in ('N','K','instance','digest','registers','spill_stores','spill_loads','stack_bytes'))
    print(k,*(x[k]['ns_per_pe_median'] for x in (old,new)),*[new[k][i] for i in ('digest','registers','spill_stores','spill_loads','stack_bytes')])
a,b=fused('fusedA-retry'),fused('fusedB')
assert a[0]==b[0] and a[2]==b[2]
for k in a[0]:
    print('label cut',k,'digest',a[0][k][0])
    for tag,x in (('before',a),('after',b)):
        w,size,g,c,t=zip(*x[1][k].values())
        print(tag,'turn %.4f [%.4f,%.4f] ms'%(median(t),min(t),max(t)),'10-turn ms %.4f min bytes %d jit/gc %.4g %.4g'%(1000*median(w),min(size),sum(c),sum(g)))
