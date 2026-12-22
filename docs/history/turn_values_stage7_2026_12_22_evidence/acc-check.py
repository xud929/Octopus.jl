"""The two CPU acceleration runs must start identically. Measure the local correction."""
import tomllib, sys, math, hashlib
from pathlib import Path
out=Path(sys.argv[1])
for T in ('Float32','Float64'):
    a,b = [tomllib.loads((out/tag/f'acceleration_{T}.toml').read_text()) for tag in ('acc0','acc1')]
    assert a['weak_strong']==b['weak_strong']
    assert not a['repeated_strong_strong']['accepted'] and not b['repeated_strong_strong']['accepted']
    assert a['repeated_strong_strong']['final']==b['repeated_strong_strong']['final']
    x,y=[r['strong_strong'] for r in (a,b)]
    assert x['initial']==y['initial'] and x['used_kbb2']==y['used_kbb2']
    assert x['used_kbb1']==y['counterfactual_frozen_kbb1']!=y['used_kbb1']
    assert x['map_exit_E0_chain']==y['recorded_reference_E0']==y['map_exit_E0_chain']
    print(T,"old",x['used_kbb1'],"local",y['used_kbb1'],"ratio",y['ratio_frozen_to_live'],"exit",y['recorded_reference_E0'])
    for i,(one,two) in enumerate(zip(x['final'],y['final'],strict=True),1):
        diff=[max(abs(f-g) for f,g in zip(v,w,strict=True)) for v,w in zip(one,two,strict=True)]
        print("beam",i,"max_abs",*diff)
        assert all(map(math.isfinite,diff))
    for tag in ('acc0','acc1'):
        print(tag,hashlib.sha256((out/tag/f'acceleration_{T}.toml').read_bytes()).hexdigest())
