"""Trace failed observable series against the frozen whole-window controls.
Run from repository root with the capture directory (contains entry, verified)
and output path. Requires local verified stage 0 and 1a stores. Descriptive
only. No floor or verdict changes. Python 3.11+.
"""
import csv
import functools
import sys
import tomllib
from pathlib import Path

sys.path.insert(0, 'validation')
import api_migration_compare as api

store=Path('result/evidence_store')
stage0=store/'turn_values_stage0_2026_12_20'
stage1a=store/'turn_values_stage1a_2026_12_20'
root=Path(sys.argv[1])
output=Path(sys.argv[2])

@functools.lru_cache(maxsize=64)
def samples(folder,backend,record):
    r=tomllib.loads((folder/backend/'api'/record).read_text())
    controls=[x for x in r['controls'] if not x['split']]
    return [api.leaves(api.physics_outputs(x,())) for x in [r,*controls]]

old=[stage0/'baseline',stage0/'repeat',stage1a/'control',stage1a/'migrated/baseline',
     stage1a/'migrated/repeat',root/'entry/baseline',root/'entry/repeat']
with (output/'verified-exceptions.tsv').open() as table, (output/'diagnostic.tsv').open('w') as log:
    writer=csv.writer(log,delimiter='\t',lineterminator='\n')
    writer.writerow('arm backend record output index initial current delta bound prior_min prior_max prior_samples prior_distinct exact_prior_occurrences'.split())
    for row in csv.DictReader(table,delimiter='\t'):
        if row['arm']=='control':
            continue
        arm,backend,record,path=[row[k] for k in ('arm','backend','record','output')]
        before=[x[path] for folder in old for x in samples(folder,backend,record)]
        after=samples(root/'verified'/arm,backend,record)[0][path]
        assert len(before)==28 and all(len(x)==len(after) for x in before)
        assert api.series_difference(before[0],after)==float(row['max_abs'])
        for i,value in enumerate(after):
            observed=[x[i] for x in before]
            delta=abs(value-observed[0])
            if delta>float(row['bound']):
                writer.writerow((arm,backend,record,path,i+1,observed[0],value,delta,row['bound'],
                    min(observed),max(observed),len(observed),len(set(observed)),observed.count(value)))

# Assess the end-of-line moment independently from the stored final
# coordinates. A lost particle contributes to neither numerator nor count.
# Float32 input is exact in Fraction. The final conversion rounds once.
import math
from fractions import Fraction

def endpoint(folder,name,path):
    _,_,beam,column=path.split('/')
    i=int(beam.removeprefix('beam'))
    data=folder/'cuda/api'
    rec=tomllib.loads((data/name).read_text())
    values=api.arrays(data/f"{Path(name).stem}_final_{i}.bin",rec['precision'])
    rows=[r for r in zip(*values,strict=True) if all(map(math.isfinite,r))]
    n=len(rows)
    a=[j for j,k in enumerate(column[1:]) for _ in range(int(k))]
    assert len(a) in (1,2)
    x=[Fraction(r[a[0]]) for r in rows]
    exact=sum(x)/n
    if len(a)==2:
        y=[Fraction(r[a[1]]) for r in rows]
        exact=sum(u*v for u,v in zip(x,y))/n-exact*sum(y)/n
    recorded=rec['outputs']['moments'][beam][column][-1]
    return n,recorded,float(exact)

with (output/'verified-exceptions.tsv').open() as table, (output/'endpoint-moments.tsv').open('w') as log:
    writer=csv.writer(log,delimiter='\t',lineterminator='\n')
    writer.writerow('arm record output live initial exact_initial current exact_current recorded_abs_delta exact_abs_delta'.split())
    for row in csv.DictReader(table,delimiter='\t'):
        if row['backend']!='cuda' or row['arm']=='control':
            continue
        arm,name,path=row['arm'],row['record'],row['output']
        n,x,u=endpoint(stage0/'baseline',name,path)
        m,y,v=endpoint(root/'verified'/arm,name,path)
        assert m==n
        writer.writerow((arm,name,path,n,x,u,y,v,abs(x-y),abs(u-v)))
