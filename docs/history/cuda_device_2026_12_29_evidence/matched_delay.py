from pathlib import Path
from statistics import median as med
from collections import defaultdict
import csv
dir=Path(__file__).resolve().parent
for suffix in ('detail','plain'):
    lines=(dir/(suffix+'.tsv')).read_text().splitlines()
    assert lines[-1].startswith('# COMPLETE')
    header=next(l[2:] for l in lines if l.startswith("# TRACE,"))
    groups=defaultdict(lambda: defaultdict(list))
    for r in csv.DictReader([header]+[x for x in lines if x.startswith('TRACE,')]):
        x={k:float(v) for k,v in r.items() if k not in ('TRACE','variant','turn_cpus') and v!='-'}
        x['outside']=x['wall_ms']-x.get('kick_ms',0.)
        x['moved']=x['cpu_start']!=x['cpu_end']
        if 'kick_ms' in x: x['reduction_excess']=x['reduction_ms']-x['kick_ms']
        groups[int(x['fixture']),r['variant']][int(r['round'])].append(x)
    assert len(groups)==42 and all(len(m)==4 and all(len(a)==7 for a in m.values()) for m in groups.values())
    for many in (False,True):
        filt=[k for k in groups if (k[0]==2)==many]
        def span(k):
            data=groups[k]
            v={j:med(x['outside'] for x in a) for j,a in data.items()}
            return (max(v.values())-min(v.values()),min(v,key=v.get),max(v,key=v.get))
        k=max(filt,key=lambda k:span(k)[0])
        delta,lo,hi=span(k)
        print(suffix,'five' if many else 'one',k,round(delta,5),'ms')
        for j in (lo,hi):
            a=groups[k][j]
            print(j,'moved',sum(r['moved'] for r in a),', '.join(f'{key}={med(x[key] for x in a):.4f}' for key in ('outside','wall_ms','cpu_ms','kick_ms','setup_ms','upload_ms','launch_ms','gap_ms','reduction_excess','kHz0','C6_count','bytes') if key in a[0]))
