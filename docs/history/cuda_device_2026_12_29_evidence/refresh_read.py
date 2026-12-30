import csv
from pathlib import Path
from statistics import median
D=Path(__file__).resolve().parent
assert (D/'refresh.run').read_text().splitlines()[-1]=='exit 0'
rows=list(csv.DictReader((D/'refresh.tsv').read_text().splitlines(),delimiter='\t'))
assert len(rows)==20 and all(r['backend']=='cuda' and r['n']=='1000000' and r['bytes_per_100']=='0' and
                            len(r['digest'])==len(r['short_digest'])==64 for r in rows)
for typ in ('Float32','Float64'):
    group=[r for r in rows if r['type']==typ]
    assert len(group)==10
    for name in ('host_pct','total_pct','short_pct'):
        v=[float(r[name]) for r in group]
        z=group[v.index(max(v))]
        print(typ,name,'min median max',min(v),median(v),max(v),'peak length / phases',z['length'],z['dynamic'])
    print(typ,sum(r['target']=='met' for r in group),'of',len(group),'met')
    print('misses',[(r['length'],r['dynamic'],r['host_pct']) for r in group if r['target']!='met'])
