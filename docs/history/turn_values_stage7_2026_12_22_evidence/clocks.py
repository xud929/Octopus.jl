"""Recheck measured extrema, both station controls and whole-call changes."""
from pathlib import Path
from statistics import median
import csv,sys
d=Path(sys.argv[1])
def rows(path):
    return list(csv.DictReader(path.open(),delimiter='\t'))
def change(new,old):
    return 100*(float(new)/float(old)-1)
def samples(r,k):
    return list(map(float,r[k].split(',')))
def six(r):
    return change(median(samples(r,"live_windows")),median(samples(r,"plain_windows")))
def label(r):
    return tuple(r[k] for k in ('backend','type','length','dynamic'))
grid=rows(d/'grid.tsv')
base={label(r):r for r in rows(d/'baseline.tsv')}
assert len(grid)==len(base)==40
for key in sorted(set(label(r)[:2] for r in grid)):
    subset=[r for r in grid if label(r)[:2]==key]
    for which in ('total_pct','six','short_pct'):
        def pct(r):
            return six(r) if which=='six' else float(r[which])
        for func in (min,max):
            x=func(subset,key=pct)
            print(*key,which,func.__name__,label(x)[2:],pct(x),'baseline',pct(base[label(x)]))
            if abs(pct(x))>15:
                print('plain/live windows',x['plain_windows'],x['live_windows'])
for a,b in zip(rows(d/'timing.tsv'),rows(Path('docs/history/turn_values_stage6_2026_12_22_evidence/timing.tsv')),strict=True):
    assert all(a[k]==b[k] for k in ('backend','precision','n','bytes100','digest','short_digest'))
    assert a['bytes100']=='0'
    print("stations",a['backend'],a['precision'],a['host_pct'],change(a['live_wall_ns'],a['fixed_wall_ns']))
for r in rows(d/'pair-cost.tsv'):
    assert r['bytes100']=='0'
    print('pair',r['backend'],r['type'],'host',r['host_ns'],r['host_pct'],'tracked',change(r['live_ns'],r['plain_ns']),
        'window',change(r['live_call'],r['plain_call']),'additional bytes',int(r['live_bytes4'])-int(r['plain_bytes4']))
    for k in ('plain_windows','live_windows'):
        samples0=samples(r,k)
        assert len(samples0)==8
        print('  ',k,min(samples0),median(samples0),max(samples0))
