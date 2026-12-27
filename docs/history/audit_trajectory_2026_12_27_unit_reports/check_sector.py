"""Run at the repo root with the directory of sector.jl outputs as argument."""
import csv
from pathlib import Path
import sys

def read(path):
    with path.open() as f:
        return list(csv.DictReader(f, delimiter='\t'))

def compare(arms, metrics):
    for key in metrics:
        pairs = [(float(a[key]),float(b[key])) for a,b in zip(arms[::2], arms[1::2])]
        print(key, "maxima", *map(max, zip(*pairs)),
              "lower/equal/higher", sum(x>y for x,y in pairs),
              sum(x==y for x,y in pairs), sum(x<y for x,y in pairs))
        if 'ratio' in key:
            print("meeting limit", *(sum(x<=1 for x in vals) for vals in zip(*pairs)))

d = Path(sys.argv[1])
here = Path(__file__).resolve().parent
sub = read(d/'substeps.tsv')
assert sub[::2] == read(here/'control.tsv')
print('substeps')
compare(sub, ('abs_px','jac_max','row_ratio6'))
hist = read(Path('docs/history/diagnostics_2026_12_27_evidence/ring_rounding.tsv'))
expected = {(r['nst'],r['variant']):r['row_ratio'] for r in hist
            if r['variant'] in ('full','wide_product')}
ring = read(d/'ring.tsv')
mapping = {'production':'full','compensated':'wide_product'}
assert {(r['nst'],mapping[r['arm']]):r['ratio4'] for r in ring
        if r['point']=='origin' and float(r['skew'])==0} == expected
for rows,keys in ((ring,('nst','skew','point')),(sub,('nst','mode','point'))):
    arm = 'arm' if rows is ring else 'variant'
    assert len(rows)%2==0
    for a,b in zip(rows[::2],rows[1::2]):
        assert (a[arm],b[arm])==tuple(mapping)
        assert all(a[k]==b[k] for k in keys)
    assert len({tuple(r[k] for k in keys) for r in rows})==len(rows)//2
assert len(ring)==4*len(expected)
print('ring')
compare(ring, ('jac_error','ratio4','ratio6','ref_defect'))
