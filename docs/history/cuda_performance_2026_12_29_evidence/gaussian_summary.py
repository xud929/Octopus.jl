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
