"""Compare the tabulated witnesses with the original repair's stored controls."""
from pathlib import Path
import sys,re
E=Path(__file__).resolve().parent
H=Path("docs/history/gaussian_standard_2026_12_29_evidence")
for tag in sys.argv[1:]:
    assert (E/(tag+'.run')).read_text().splitlines()[-1]=='exit 0',tag
    name='checks-transition' if tag=='transition' else 'after-'+tag.replace('windows','windows-')
    now=(E/(tag+'.tsv')).read_text().strip().splitlines()
    old=(H/(name+'.txt')).read_text().strip().splitlines()
    assert now and len(old)>=len(now)
    print(tag,len(now),"unchanged lines",sum(x==y for x,y in zip(now,old)))
    if tag.startswith('windows'):
        cases=[l for l in now if l.startswith('case ')]
        assert len(cases)==14 and all(l.endswith(' verified=true violations=String[]') for l in cases)
        rows=[l.split('\t') for l in now if '\t' in l]
        assert len(rows)==84
        print('400 particles',len(cases),'max CPU/CUDA/cross',*[max(float(r[k]) for r in rows) for k in (3,4,5)])
    if tag=='witness':
        rows=[l.split(',') for l in now[1:]]
        assert len(rows)==24
        print('2000 particles',len(rows),'max CPU/CUDA/cross',*[max(float(r[k]) for r in rows) for k in (4,5,6)])
    if tag=='float32-check':
        print('changed hash',sum('moved = true' in l for l in now),'of',len(now))
    for j,(a,b) in enumerate(zip(now,old)):
        if a!=b:
            print('first difference',j+1,a[:220],b[:220])
            break
if 'store32' in sys.argv:
    import runpy
    controls=runpy.run_path(H/"analyze.py")
    read=controls['stores']
    read.__globals__['lines']=lambda tag:(E/(tag.removeprefix('after-')+'.tsv')).read_text().splitlines()
    read()
    if (E/'float32-check-final.tsv').exists():
        assert (E/'float32-check-final.run').read_text().splitlines()[-1]=='exit 0'
        read.__globals__['lines']=lambda tag:(E/(tag.removeprefix('after-')+('-final' if tag.endswith('check') else '')+'.tsv')).read_text().splitlines()
        print('final production launches')
        read()
