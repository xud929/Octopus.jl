from pathlib import Path
from statistics import median
from collections import defaultdict
import runpy,sys,csv
R=Path(__file__).resolve().parent
U=Path("docs/history/gaussian_selection_2026_12_28_evidence/U1")
def read(tag):
    assert (R/(tag+'.run')).read_text().splitlines()[-1]=='exit 0'
    return (R/(tag+'.tsv')).read_text().splitlines()
for tag in sys.argv[1:]:
    rows=read(tag)
    if tag=='replay':
        runpy.run_path(U/'analyze.py')['timing'](str(R/'replay.tsv'))
    elif tag.startswith(('plain','detail')):
        data=defaultdict(lambda:defaultdict(list))
        hdr=next(l[2:] for l in rows if l.startswith("# TRACE,"))
        table=list(csv.DictReader([hdr]+[r for r in rows if r.startswith('TRACE,')]))
        assert len(table)==1176
        assert any(l.startswith("# COMPLETE ") for l in rows)
        for l in table:
            metric=float(l['wall_ms'])-(0 if l['kick_ms']=='-' else float(l['kick_ms']))
            data[l['variant'],int(l['fixture'])][int(l['round'])].append(metric)
        print(tag,'rows',len(table),'nonzero JIT/GC',sum(float(l['jit_ms'])+float(l['gc_ms'])>0 for l in table),
              'migrations',sum(l['cpu_start']!=l['cpu_end'] for l in table))
        assert len(data)==42
        for (v,f),rounds in sorted(data.items()):
            assert len(rounds)==4 and all(len(x)==7 for x in rounds.values())
            med=[median(x) for x in rounds.values()]
            print(tag,f,v,'medians',*[round(x,4) for x in med],'span',round(max(med)-min(med),4))
    elif tag.startswith('delays'):
        assert rows[-1].startswith('# identical six')
        data=defaultdict(list)
        for l in csv.DictReader(r for r in rows if not r.startswith('#')):
            if int(l['i'])<=3:continue
            data[l['ns'],l['mode'],l['events']].append(l)
        assert len(data)==14
        for k,v in sorted(data.items()):
            assert len(v)==56
            metrics=['wall_ms','cpu_ms','setup_ms','launch_ms','wait_ms','reduction_ms','kernel_ms','bytes']
            print(k,*[round(median(float(t[m]) for t in v),4) for m in metrics],
                  'nonzero JIT/GC',sum(float(t['jit_ms'])+float(t['gc_ms'])>0 for t in v))
        for k,v in sorted(data.items()):
            med=[]
            for r in range(1,9):
                x=[float(t["wall_ms"])-float(t["kernel_ms"]) for t in v if int(t['round'])==r]
                assert len(x)==7
                med.append(median(x))
            print(k,"outside events or whole wall, block medians",*[round(x,4) for x in med],
                  "span",round(max(med)-min(med),4))
