"""Run in the project root. Compare two independently measured refresh grids by case."""
from pathlib import Path
import csv
import sys
def data(path):
    rows = {}
    for r in csv.DictReader(path.open(),delimiter='\t'):
        key = tuple(r[k] for k in ('backend','type','n','length','dynamic'))
        assert key not in rows
        assert r['bytes_per_100']=='0'
        rows[key]=r
    return rows
base = Path(sys.argv[1])
controls = [data(Path('docs/history/turn_values_stage6_2026_12_22_evidence/grid.tsv')),data(base/'baseline.tsv')]
current = data(base/'grid.tsv')
assert current and all(s.keys()==current.keys() for s in controls)
for key,r in current.items():
    for s in controls:
        for c in ['digest','short_digest']:
            assert s[key][c] == r[c], (c,key,s[key][c],r[c])
print(len(current),'cases match both controls including both hashes')
for backend,T in sorted(set(k[:2] for k in current)):
    rows=[r for k,r in current.items() if k[:2]==(backend,T)]
    print(backend,T,len(rows),'peak host %',max(float(r['host_pct']) for r in rows))
    for c in ['total_pct','short_pct']:
        vals=[float(r[c]) for r in rows]
        print(c,min(vals),max(vals))
    changes=[]
    for r in rows:
        a,b=([float(v) for v in r[c].split(',')] for c in ['plain_windows','live_windows'])
        import statistics
        changes.append(100*(statistics.median(b)/statistics.median(a)-1))
    print('six-turn calls',min(changes),max(changes))
    if backend=='cuda':
        print('misses',[(r['length'],r['dynamic'],r['host_pct']) for r in rows if r['target']!='met'])
