"""Summarize the two stages' controls and separate trajectory from observable failures."""
from pathlib import Path
from collections import Counter
import csv
root = Path(__file__).resolve().parent
def rows(path):
    with path.open() as f:
        return list(csv.DictReader(f,delimiter='\t'))
for label,folder in [('intermediate',root/'intermediate'), ('integrated',root)]:
    archive=folder/'stage3'
    runs=rows(archive/'cases.tsv')
    issues=rows(archive/'exceptions.tsv')
    keys=('arm','backend','record')
    failed={tuple(x[k] for k in keys) for x in runs if x['accepted']=='False'}
    assert failed=={tuple(x[k] for k in keys) for x in issues}
    assert len(runs)==320 and len({tuple(x[k] for k in keys) for x in runs})==320
    assert all(d['compiled_projected']=='True' and d['configuration']=='equal' for d in runs)
    assert all(float(d['endpoint_max_abs']) <= float(d['bound']) for d in runs)
    print(label,len(runs),'endpoint comparisons inside bounds')
    for device in ('cpu','cuda'):
        failures=[x for x in issues if x['backend']==device]
        other={d['record'] for d in failures if d['arm'] in ('control','same_tree')}
        changed={d['record'] for d in failures if d['arm'] in ('baseline','repeat')}
        repeat={r['record'] for r in rows(folder/'api.tsv') if r['backend']==device and
                r['baseline_final_sha256']!=r['repeat_final_sha256']}
        if device=='cpu': assert not repeat
        print(device,'diagnostic exceptions',len(failures),'across',len(other|changed),'records')
        print('  cross-stage records',len(changed),'also seen in controls',len(changed&other))
        print('  unequal endpoint hashes across repeats',len(repeat))
        for name in sorted(other|changed):
            relevant=[d for d in failures if d['record']==name]
            stats=Counter((r['arm'],r['output'].strip('/').split('/')[0]) for r in relevant)
            print(' ',name, 'endpoint changed' if name in repeat else 'endpoint identical',dict(stats))
