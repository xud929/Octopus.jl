"""Check the direct spec runs against the analysis, then summarize its grid."""
import csv
from collections import Counter
from pathlib import Path
import sys

direct, measured = map(Path,sys.argv[1:])
original = {}
for row in csv.reader(direct.open(),delimiter='\t'):
    family,h,k,n,order,model,warning,alive,loss,*optics = row
    key = (family,h,k,order,n,model)
    assert key not in original
    original[key] = [warning,alive,loss,*optics]
rows = list(csv.DictReader(measured.open(),delimiter='\t'))
assert len(rows)==72 and len(original)==144
compared = 0
for row in rows:
    pair = tuple(row[c] for c in ('family','angle_or_cells','k1','order','nst'))
    for arm, model in [('test','drift_kick'),('ref','exact')]:
        expected = original.pop(pair+(model,))
        assert expected[1:3] == [row[arm+'_alive'],row[arm+'_first_loss']]
        if arm == 'test':
            assert expected[0] == row['warnings']
        if row[arm+'_status']=='available':
            assert expected[6] in ('passed','degraded')
            x,y = [list(map(float,x.split(','))) for x in [row[arm+'_tunes'],expected[8]]]
            assert max(abs(a-b) for a,b in zip(x,y,strict=True)) < 1e-11
            compared += 1
        if expected[6] == 'error':
            assert row[arm+'_linear'] in ('nonfinite_orbit','nonsymplectic')
assert not original
print('72 matched pairs, all survivor counts and first losses reproduced, comparable tune vectors',compared)
for order in ('2','4'):
    r = [x for x in rows if x['order']==order]
    print('order',order,'survival',dict(Counter(x['survival'] for x in r)))
    print('candidate tune status',dict(Counter(x['test_status'] for x in r)))
    print('reference tune status',dict(Counter(x['ref_status'] for x in r)))
    for n in ('1','2','4','8'):
        series = [x for x in r if x['nst']==n and x['tune_shift']!='unavailable']
        def size(row):
            return max(abs(float(y)) for y in row['tune_shift'].split(','))
        worst = max(series,key=size)
        print('nst',n,'usable',len(series),'max fractional difference',size(worst),worst['family'],worst['angle_or_cells'])
for r in rows:
    if r['family']=='cf' and r['angle_or_cells']=='8':
        print('eight cells',r['order'],r['nst'],r['reference_cos_y'],r['continuum_cos_y'])
    if r['family']=='dba' and r['angle_or_cells']=='0.6':
        print('DBA 0.6',r['order'],r['nst'],r['test_first_loss'],r['tune_shift'])
