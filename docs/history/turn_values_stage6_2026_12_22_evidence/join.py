"""Compare per-rank program receipts. Run on a folder of count:layout launches."""
from pathlib import Path
import hashlib,sys
def read(run):
    n=int(run.name.split(":")[0])
    ranks=[(run/f'rank_{r}.txt').read_text().splitlines() for r in range(n)]
    out={}
    for i,lines in enumerate(ranks):
        assert lines[-1]==f'MPI-PROGRAM rank={i} nranks={n} refusals={19 if n>1 else 0} OK'
        for line in lines:
            if line.startswith("MPI-PROGRAM-BEAM-"):
                key,r,text=line.split(" ",2)
                assert int(r)==i
                coord=text.split(" | ")
                assert len(coord)==6
                out.setdefault(key,[]).append(coord)
            if line.startswith("MPI-PROGRAM-ROWS-"):
                key,text=line.split(" ",1)
                assert i==0 and key not in out
                out[key]=text
    assert len(out)==8
    for k,b in out.items():
        if '-BEAM-' in k:
            assert len(b)==n
            cols=[' '.join(col) for col in zip(*b)]
            assert all(len(x.split())==129 for x in cols)
            out[k]=' | '.join(cols)
    return out
root=Path(sys.argv[1])
base=read(root/"1:chunk_aligned")
for p in sorted(root.glob('*:*')):
    got=read(p)
    assert got==base, p.name
    print(p.name,"six coordinates, source outputs, fields and window references match",len(got),"series")
for k,v in sorted(base.items()):
    print(k,hashlib.sha256(v.encode()).hexdigest())
