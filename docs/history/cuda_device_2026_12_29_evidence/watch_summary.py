"""Report observed affinity and SMT use during the tracking child."""
import sys,csv,datetime,statistics as st
from pathlib import Path
f=Path(sys.argv[1])
rows=list(csv.reader(f.read_text().splitlines(),delimiter='\t'))
assert rows[0][0]=='start' and rows[-1][0]=='exit' and rows[-1][-1]=='0'
def dt(x): return datetime.datetime.strptime(x,'%Y-%m-%dT%H:%M:%S%z')
def select(k):return [v for v in rows if v[0]==k]
def stats(v):
    v=list(v)
    return len(v),round(min(v),3),round(st.median(v),3),round(max(v),3)
print('worker parent, tracking CPU masks',*rows[0][2:4])
host=select('host')
print('all load (n, min, median, max)',stats(float(v[2]) for v in host))
print('GPU sample counts with clients',sum(v[5]!='-' for v in host),'external',sum(v[6]!='-' for v in host))
for row in select('tracking_start'):
    pid=row[2]
    found=next(v for v in select('tracking_mask') if v[2]==pid)
    stop=next((v for v in select('tracking_exit_observed') if v[2]==pid),rows[-1])
    window=[v for v in host if dt(row[1])<=dt(v[1])<=dt(stop[1])]
    masks={v[-1] for v in select('worker') if v[2]==pid}
    print('pid',pid,'start',row[1],'age s',row[3],'stop poll',stop[1],'mask',found[3],'observed',sorted(masks))
    print('tracking load',stats(float(v[2]) for v in window))
    print('GPU samples, child present, sharing, external',len(window),sum(pid in v[5].split(',') for v in window),
          sum(pid in v[5].split(',') and ',' in v[5] for v in window),sum(v[6]!='-' for v in window))
    print('client high water',max(len(v[5].split(',')) if v[5]!='-' else 0 for v in window))
    for i in range(4):
        vec=[v[7].split(',')[i].split('=') for v in window]
        assert len(set(x[0] for x in vec))==1
        primary,sibling=zip(*(map(float,x[1].split('+')) for x in vec))
        print(vec[0][0],'logical utilization percentages, primary',stats(primary),'sibling',stats(sibling),
              'samples both over 10%',sum(x>10 and y>10 for x,y in zip(primary,sibling)))
    assert masks=={found[3]},masks
assert len(select('tracking_start'))==1
