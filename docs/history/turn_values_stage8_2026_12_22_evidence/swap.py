"""Match digests before interpreting any wall time. Input directory has before.tsv and after.tsv."""
import csv, statistics, sys
from pathlib import Path
root=Path(sys.argv[1])
def rows(file):
    with (root/file).open() as stream:
        return list(csv.DictReader(stream,delimiter='\t'))
a,b=rows("before.tsv"),rows("after.tsv")
assert len(a)==len(b)==216
for r,s in zip(a,b):
    assert all(r[k]==s[k] for k in ("T","aperture","N","trial","arm","table","coordinates"))
    for q in (r,s):
        rebuild=q is r and q["arm"]=="swap" and q["aperture"]=="true"
        assert int(q['calls'])==int(q['arm']=='synthesis' or rebuild),(r,s)
        assert (q['same']=='false')==rebuild
def point(r):
    return r["T"],r["aperture"],int(r["N"]),r["arm"]
print('T aperture N arm old_us new_us old_bytes new_bytes old_calls new_calls')
for key in sorted(set(map(point,a))):
    old,new=([r for r in group if point(r)==key] for group in (a,b))
    assert len(old)==len(new)==9
    print(*key,*(statistics.median(int(q[k]) for q in g)/(1000 if k=="ns" else 1)
                 for k in ("ns","bytes","calls") for g in (old,new)))
