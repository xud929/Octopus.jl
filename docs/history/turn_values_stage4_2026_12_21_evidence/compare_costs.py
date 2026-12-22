"""From this evidence directory run python3 compare_costs.py on the saved tables."""
import csv,statistics
from pathlib import Path
root = Path(__file__).resolve().parent
def read(label,keys):
    with (root/(label+'.tsv')).open() as f:
        rows=list(csv.DictReader(f,delimiter='\t'))
    table={tuple(r[c] for c in keys.split()):r for r in rows}
    assert len(rows)==len(table) and table
    return table
def agree(x,y,fields):
    assert x.keys()==y.keys()
    for k in x:
        for col in fields.split():
            assert x[k][col] == y[k][col],(k,col,x[k][col],y[k][col])
def summary(name,table):
    for platform in sorted(set(k[:2] for k in table)):
        rows=[r for k,r in table.items() if k[:2]==platform]
        worst=max(rows,key=lambda r:float(r['host_pct']))
        for label in ['host_ns','host_pct','total_pct','six_pct','short_pct','convert_raw_ns','convert_ready_ns']:
            if label.startswith("convert") and platform[0]=='cpu':
                continue
            def metric(r):
                if label=='six_pct':
                    def mid(s):return statistics.median(map(float,r[s].split(',')))
                    return 100*(mid('live_windows')/mid('plain_windows')-1)
                return float(r[label])
            v=[metric(r) for r in rows]
            print(name,*platform,label,min(v),max(v))
        print('peak host',*platform,worst['length'],worst['dynamic'])
keys='backend type n length dynamic'
a,b=(read(n,keys) for n in ('first','baseline'))
assert len(a)==40
agree(a,b,'digest short_digest bytes_per_100')
print('Control repeat matched both digests and allocation on',len(a),'rows')
keys='backend type n line turns'
pre,post=[read(n,keys) for n in ('allocation-before','allocation-after')]
agree(pre,post,'plain_digest live_digest max_abs')
assert len(pre)==16 and all(r['bytes_per_100']=='0' for r in post.values())
print('Smoke comparisons',len(pre),'matching rows, including separately measured device deltas')
for k,r in pre.items():
    if k[-1]=='6':print('warm bytes per refresh',*k,float(r['bytes_per_100'])/100,0)
if (root/'grid.tsv').is_file():
    grid=read('grid','backend type n length dynamic')
    agree(b,grid,'digest short_digest bytes_per_100')
    assert all(r['bytes_per_100']=='0' for r in grid.values())
    print('Regular and single-turn grid digests and allocation matched',len(grid))
    summary('control',b)
    summary('stage4',grid)
    for label in ('grid','placements'):
        rows=grid if label=='grid' else read(label,keys)
        gpu=[r for k,r in rows.items() if k[0]=='cuda']
        print(label,'CUDA host fractions below 1 percent',sum(float(r['host_pct'])<1 for r in gpu),'of',len(gpu))
    for k,r in rows.items():
        assert r['bytes_per_100']=='0'
        if k[0]=='cpu':assert r['plain_digest']==r['live_digest']
        wall_delta = 100*(float(r['live_wall'])/float(r['plain_wall'])-1)
        turn_delta = 100*(float(r['live_ns'])/float(r['plain_ns'])-1)
        print('placement',*k,r['host_ns'],r['host_pct'],turn_delta,wall_delta,r['raw'],r['ready'],r['max_abs'])
