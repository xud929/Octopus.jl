"""Check and report the MPI timing and station clocks after the runs."""
import csv,sys,statistics as st
from pathlib import Path
def rows(path):
    return list(csv.DictReader(path.open(),delimiter="\t"))
d=Path(sys.argv[1])
old=Path("docs/history/turn_values_stage5_2026_12_22_evidence")
for now,then in zip(rows(d/'timing.tsv'),rows(old/'timing.tsv'),strict=True):
    assert now['bytes100']=='0'
    assert all(now[k]==then[k] for k in ('backend','precision','n','digest','short_digest'))
    a,b=[float(now[s]) for s in ['fixed_wall_ns','live_wall_ns']]
    print('station',now['backend'],now['precision'], 'host %', now['host_pct'], 'complete call %',100*(b/a-1))
for rank in (0,1):
    data=rows(d/f'mpi{rank}.tsv')
    assert len(data)==8
    for i in range(0,8,2):
        a,b=data[i:i+2]
        assert (a['K'],b['K'])==('0','7')
        assert a['endpoint']==b['endpoint']
        assert a['rank']==b['rank']==str(rank)
        for r in [a,b]:
            assert int(r['row_votes'])==int(r['fills'])==(36 if r['K']=='0' else 6)
            ns=[int(x)/36 for x in r['wall_ns'].split(',')]
            assert len(ns)==8
            print('rank',rank,r['type'],r['profile'],'K',r['K'],'turn us',*(round(x/1000,3) for x in (min(ns),st.median(ns),max(ns))),'minimum window bytes',min(int(x) for x in r['bytes'].split(',')))
