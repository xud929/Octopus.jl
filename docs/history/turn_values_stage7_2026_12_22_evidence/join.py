"""Read paired reference receipts at their global macro-particle indices."""
import sys,re,hashlib,math
from pathlib import Path
def collect(root):
    beams={}
    for path in sorted(root.glob("rank_*.txt")):
        rank=int(path.stem.split("_")[-1])
        n,shard=root.name.split(":")
        n=int(n)
        lines=path.read_text().splitlines()
        assert f'MPI-PAIRED rank={rank} nranks={n} trials=2 refusals={9 if n>1 else 0} OK' in lines,path
        rows=[r for r in lines if r.startswith("MPI-PAIRED-BEAM-")]
        assert len(rows)==4
        for r in rows:
            label,sr,values=r.split(' ',2)
            assert int(sr)==rank
            cols=[list(map(float,c.split())) for c in values.split("|")]
            assert len(cols)==6
            beams.setdefault(label,{})[rank]=cols
    for label,pieces in beams.items():
        assert set(pieces)==set(range(n))
        joined=[[x for i in range(n) for x in pieces[i][k]] for k in range(6)]
        assert all(len(c)==128+int(label[-1]) and all(map(math.isfinite,c)) for c in joined)
        yield label, joined
def norm(c):return math.sqrt(sum(v*v for v in c))
base=Path(sys.argv[1])
ref=dict(collect(base/'1:chunk_aligned'))
assert len(ref)==4
for child in sorted(base.glob('*:*')):
    actual=dict(collect(child))
    assert actual.keys()==ref.keys()
    for key,cols in sorted(actual.items()):
        delta=[norm([x-y for x,y in zip(a,b,strict=True)])/norm(b) for a,b in zip(cols,ref[key],strict=True)]
        bound=32*2**-23 if 'Float32' in key else 1.e-12
        print(child.name,key,hashlib.sha256(repr(cols).encode()).hexdigest(),max(delta),bound,sep='\t')
        assert max(delta)<=bound
