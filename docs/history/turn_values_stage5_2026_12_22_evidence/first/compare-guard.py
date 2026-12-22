"""Compare a capture from turn_value_preservation.py collect with the stage 4 archive."""
from pathlib import Path
import sys
import tomllib
from collections import Counter
import numpy as np
stage4=Path('result/evidence_store/turn_values_stage4_2026_12_21')
trial=Path(sys.argv[1])
def pairs(root):
    return dict(line.split('\t',1) for line in (root/'summary/exact.tsv').read_text().splitlines())
old,new=map(pairs,(stage4,trial))
assert old.keys()==new.keys()
diff=sorted(k for k in old if old[k]!=new[k])
print('different keys',len(diff),'of',len(old),Counter('.'.join(k.split('.')[:2]) for k in diff))
for k in diff:
    p,q=stage4/'baseline/cuda',trial/'baseline/cuda'
    assert k.startswith('cuda.')
    if '.api.' in k and k.endswith('.final'):
        stem=k.split('.')[2]
        files=[f'api/{stem}_final_{j+1}.bin' for j in range(len(old[k].split(',')))]
    elif '.fixtures.rf.' in k:
        files=['fixtures/'+k[len('cuda.fixtures.'):].split('.coordinates')[0]+'.bin']
    elif '.ramp.' in k:
        _,_,stem,turn=k.split('.')
        a,b=[tomllib.loads((r/'ramp'/(stem+'.toml')).read_text()) for r in (p,q)]
        assert a['initial_digest']==b['initial_digest']
        x,y=[next(t['coordinates'] for t in s['rows'] if t['next_turn']==int(turn)) for s in (a,b)]
        print(k, np.max(np.abs(np.array(x)-np.array(y))))
        continue
    else:
        raise ValueError(k)
    for f in files:
        x,y=[np.fromfile(root/f,np.float32 if 'Float32' in k else np.float64) for root in (p,q)]
        assert np.array_equal(np.isnan(x),np.isnan(y))
        print(f, int((np.isfinite(x)&(x!=y)).sum()), np.nanmax(abs(x-y)))
