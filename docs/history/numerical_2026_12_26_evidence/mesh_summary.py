"""Filter the mesh probe's rows, verify completeness and report order sensitivity."""
from pathlib import Path
import sys
import csv
from collections import defaultdict

source, dest = map(Path, sys.argv[1:])
groups = defaultdict(list)
with dest.open('x') as out:
    for row in csv.reader(source.open(),delimiter='\t'):
        if len(row)==1 and row[0].startswith("PIC Green cache:"):
            continue
        assert len(row)==10 and row[5]=='27'
        groups[tuple(row[i] for i in (0,1,3,4))].append(row)
        print(*row, sep='\t',file=out)
assert len(groups)==96
for rows in groups.values():
    assert [r[2] for r in rows]==list("12345678")
    assert len({tuple(r[7:]) for r in rows})==1
spread = {k:max(float(r[6]) for r in rows)-min(float(r[6]) for r in rows) for k,rows in groups.items()}
print('groups',len(spread),'varying',sum(d>0 for d in spread.values()),'max spread',max(spread.values()))
print('reversal changes',sum(rows[0][7]!=rows[0][8] for rows in groups.values()))
