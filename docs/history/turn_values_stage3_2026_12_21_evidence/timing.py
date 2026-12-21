"""Point this at the evidence directory to compare baseline, grid and generator TSVs."""
import csv,sys,statistics
from pathlib import Path
root=Path(sys.argv[1])
def median(samples):
    return statistics.median(map(int,samples.split(",")))
def read(name):
    with (root/(name+'.tsv')).open() as f:
        return list(csv.DictReader(f,delimiter='\t'))
def by_table(rows,cols):
    result={tuple(r[c] for c in cols):r for r in rows}
    assert len(result)==len(rows)
    return result
grid=['backend','type','n','length','dynamic']
a,b=(by_table(read(n),grid) for n in ('baseline','grid'))
assert len(a)==40 and a.keys()==b.keys()
for key in a:
    for field in ('digest','short_digest'):
        assert a[key][field]==b[key][field],(key,field)
    assert a[key]['bytes_per_100']==b[key]['bytes_per_100']=='0',key
print('All 40 regular and 40 single-turn coordinate digests match. Both grids allocated 0 B for 100 host refreshes.')
for label,arm in (('baseline',a),('grid',b)):
    for device in ('cpu','cuda'):
        for t in ('Float32','Float64'):
            rows=[r for k,r in arm.items() if k[:2]==(device,t)]
            assert len(rows)==10
            peak=max(rows,key=lambda r:float(r['host_pct']))
            print(label,device,t, 'peak host %',peak['host_pct'],'entries',peak['length'],'dynamic',peak['dynamic'])
            for f in ('host_ns','total_pct','short_pct','six_pct'):
                v=[float(r[f]) if f!='six_pct' else 100*(median(r['live_windows'])/median(r['plain_windows'])-1)
                   for r in rows]
                print(f, min(v),max(v))
            if device=='cuda':
                print('met',sum(float(r['host_pct'])<1 for r in rows),'of',len(rows))
for device in ('cpu','cuda'):
    for t in ('Float32','Float64'):
        data=[r for r in read('generator') if (r['backend'],r['type'])==(device,t)]
        assert len(data)==8
        for window in ('1','9'):
            rows=[r for r in data if r['turns']==window]
            assert len({r['digest'] for r in rows})==1 and len({r['k'] for r in rows})==4
            for r in rows:
                print(device,t,window,r['k'], r['bytes_per_100'], *(round(float(r[f]),5)
                    for f in ('host_ns','live_ns','wall_ns','host_pct')))
