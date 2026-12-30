"""Check paired data using the prior study's unchanged physics reader."""
from pathlib import Path
import sys,runpy
root=Path(__file__).resolve().parent
m=runpy.run_path("docs/history/gaussian_standard_2026_12_29_evidence/analyze.py")
def lines(name):
    return (root/(name+'.tsv')).read_text().splitlines()
m['weak'].__globals__['lines']=lines
for dev in sys.argv[1:]:
    m["compare"]('first-open','first-start',dev)
    assert m['long_live']('first-open',dev)==m['long_live']('first-start',dev)
    if dev=='cpu':
        m['compare']('first-start','first-final',dev)
        assert m['long_live']('first-final',dev)==m['long_live']('first-start',dev)
        for name,prefix,count in (('weak','# control ',64),('live','physics ',16)):
            def payload(tag):
                out=[]
                for s in lines(f'first-{tag}-{name}-cpu'):
                    if s.startswith(prefix):out.append(s.split('digest=')[-1] if name=='weak' else s)
                return out
            a,b=map(payload,('start','final'))
            print(name,"same records",sum(x==y for x,y in zip(a,b,strict=True)),len(a),len(b))
            assert a==b and len(a)==count
    if dev=='cuda' and (root/'first-final-live-cuda.tsv').exists():
        for cmd in ('weak','long','live'):
            assert lines('first-final-'+cmd+'-cuda')[0].startswith('# loaded ')
            assert (root/('first-final-'+cmd+'-cuda.run')).read_text().splitlines()[-1]=='exit 0'
        m['compare']('first-start','first-final',dev)
        assert m['long_live']('first-final',dev)==m['long_live']('first-start',dev)
        for name,prefix,n in (('weak','# control ',64),('long','result ',8),('live','physics ',16)):
            def recorded(tag):
                return [s.split(' digest=')[-1] for s in lines(f'first-{tag}-{name}-cuda') if s.startswith(prefix)]
            x,y=recorded('start'),recorded('final')
            same=sum(a==b for a,b in zip(x,y,strict=True))
            assert len(y)==n
            print('matching',name,same,'of',n)
            if name=='weak':assert x==y
        import re
        from statistics import median
        for kind in ('gaussian','hybrid'):
            def obs(tag):
                return [l for l in lines(f'first-{tag}-live-cuda') if l.startswith('physics (kind = :'+kind+',')]
            old,new=map(obs,('start','final'))
            assert len(old)==len(new)==8
            print(kind,'identical rows',sum(a==b for a,b in zip(old,new)))
            for key in ('qmean','emit','lum_mean','lum_range'):
                def vector(s):
                    return list(map(float,re.search(r'\b'+key+r' = \(?([.e\d+-]+(?:, [.e\d+-]+)*)',s)[1].split(', ')))
                values=[abs(x-y) if key=='qmean' else abs(x/y-1) for a,b in zip(old,new)
                        for x,y in zip(vector(a),vector(b),strict=True)]
                print(kind,key,'change',max(values))
            for regime in ('near','flat'):
                for method in ('Standard','Variant'):
                    def times(tag):
                        pat=r'^sample \(kind = :'+kind+', regime = :'+regime+r'\) \(id = :'+method+r', turns = 64, r = (\d+), wall = ([^,]+)'
                        v=[float(re.search(pat,l)[2])*1000/64 for l in lines(f'first-{tag}-live-cuda') if re.search(pat,l)]
                        assert len(v)==7
                        return v
                    a,b=map(times,('start','final'))
                    print(kind,regime,method,'ms/turn change %',round(median(a),4),round(median(b),4),round(100*(median(b)/median(a)-1),2),'overlap',min(b)<=max(a) and min(a)<=max(b))
