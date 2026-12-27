"""Run from the repository root after regenerating the small evidence tables."""
from collections import defaultdict
from pathlib import Path
import csv
import sys
import re
import tomllib
import hashlib

D = Path(__file__).resolve().parent
base = Path(sys.argv[1]) if len(sys.argv)>1 else Path("result/evidence_store/numerical_2026_12_26")
api = base / 'capture'
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def rows(name):
    return csv.reader((D/name).open(), delimiter='\t')

def data(name):
    return list(csv.DictReader((D/name).open(), delimiter='\t'))

def warnings(path):
    rows = list(filter(lambda s:s.startswith(("DBA","CF ")),path.read_text().splitlines()))
    assert len(rows)==60
    counts = [0,0]
    for r in rows:
        alive, lost, w = map(int,re.search(r"alive\s+(\d+) / 400 after 1000 turns, first loss\s+(\d+), warnings (\d+)",r).groups())
        if ':exact' in r:
            keeps = alive == 400
        elif keeps and (w>0)==(alive==400):
            counts[int(w>0)] += 1
    print(path.name, 'silent, warned successes', counts)
    return rows
old=warnings(D/'u7-f6465de4.txt')
prior=warnings(D/'u7-df4f7f0a.txt')
current=warnings(D/'u7-ae4ecf99.txt')
source=Path("docs/history/simplification_batch_s2_2026_12_11_evidence/U7/out/lattices2.out")
assert warnings(source)==old
assert [r.split(', warnings')[0] for r in prior] == [r.split(', warnings')[0] for r in current]
print('Changed rows between original and pre-cutoff revision', [i+1 for i,(x,y) in enumerate(zip(old,prior)) if x!=y])

def readings(path):
    return [r for r in rows(path) if len(r)==8 and r[0] in ('Float32','Float64')]
a,b = (readings('frames-'+n+'.txt') for n in ('before','after'))
assert len(a)==36 and a==b
print('Girder turn and coordinate rows compared', len(a))
for backend in ('cpu','cuda'):
    cases = [r for r in data('cases.tsv') if r['backend']==backend]
    misses = [r for r in data('exceptions.tsv') if r['backend']==backend]
    assert len(cases)==40 and all(r['configuration']=='equal' and r['compiled_projected']=='True' for r in cases)
    assert all(float(r['endpoint_max_abs'])<=float(r['bound']) for r in cases)
    print(backend,'passed',sum(r['accepted']=='True' for r in cases),'of',len(cases),
          'nonidentical endpoint values',sum(float(r['endpoint_max_abs'])>0 for r in cases),
          'max',max(float(r['endpoint_max_abs']) for r in cases),'misses',len(misses))
    for arm in ('baseline','repeat'):
        p=api/arm/backend/'api'
        env=tomllib.loads((p/'environment_rank0.toml').read_text())
        assert env['config']['backend']==backend and env['threads']==4
        print(arm,backend,env['julia'],env['device'],env['blas_threads'],env['fftw_threads'],env['manifest_sha256'])

variants = defaultdict(set)
for row in rows('mesh.tsv'):
    case,prec,rep,beam,col,n,actual,canonical,rev,h = row
    variants[case,prec,beam,col].add(float(actual))
    name = f'{case}_{prec}_artifact_rank0_final_{beam}.bin'
    assert digest(api/'baseline/cpu/api'/name)==h
print('CPU recorded means varying',sum(len(s)>1 for s in variants.values()),'of',len(variants),
      'max spread',max(max(s)-min(s) for s in variants.values()))
obs = defaultdict(dict)
deposits = 0
for row in rows('spectral.tsv'):
    if row[0]=='deposit':
        deposits+=1
        assert row[-1]=='32'
        continue
    _,case,prec,rep,name,t,h,measurement,start,n = row
    assert n=='8'
    assert digest(base/'spectral1'/f'{case}_{prec}_{rep}_{name}_{t}.bin')==h
    assert digest(api/'baseline/cuda/api'/f'{case}_{prec}_artifact_rank0_initial_{name[-1]}.bin')==start
    obs[case,prec,name,t][rep]=(h,measurement)
assert len(obs)==24 and deposits==8 and all(len(v)==4 for v in obs.values())
for t in ('0','1','2'):
    pairs = [v for k,v in obs.items() if k[-1]==t]
    print('spectral turn',t,'of',len(pairs),'coordinate sets varying',sum(len({h for h,m in v.values()})>1 for v in pairs),
          'moment sets varying',sum(len({m for h,m in v.values()})>1 for v in pairs))
