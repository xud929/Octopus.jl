"""Check archived plane and trajectory tables with Python 3.11 at repo root.
The six clocks per input and trajectory output formats match the prior study.
"""
from pathlib import Path

source = Path(__file__).resolve().parent.parent / "trajectory_2026_12_27_evidence" / "verify.py"
body = source.read_text()
# Retain the controls comparing complete historical input identities, sorted
# outputs, CUDA clocks and independent trajectory playback. Replace only
# the assertions for the old variable exponent and negative bias witness.
checks = body[:body.index("def sector():")]
for old, new in (
    ("int(r[-3])", "int(r[-4])"),
    ("in (0,-int(r[1]))", "==0"),
    ("==[0,-170667]", "==[0]*8"),
    ("==64-max(4,int(r[4])).bit_length()", "==62"),
):
    assert checks.count(old) == (2 if old == "int(r[-3])" else 1)
    checks = checks.replace(old, new)
exec(compile(checks, str(source), "exec"))
planes()
for key in ("boundary", "bias", "tiny"):
    data = rows("planes.tsv", key)
    assert len(data) == dict(boundary=4, bias=8, tiny=4)[key]
    for r in data:
        if key == "boundary":
            assert float(r[3]) == float(r[4]) > 0 and float(r[5]) == float(r[6]) == 0
        if key == "tiny":
            assert float(r[4]) == float(r[5]) == float(r[6]) > 0 and float(r[7]) == 0
        print(*r)
trajectories()
# Recheck the same coverage on runs 1 and 3. Keep run 2 visible because
# the concurrent CPU load began after the original two launches started.
print("replication with fixed CPU affinity in process 3")
replication = checks[checks.index("def trajectories():"):]
assert "trajectory2.tsv" in replication and "traces.tsv" in replication
replication = replication.replace("trajectory2.tsv", "trajectory3.tsv").replace("traces.tsv", "traces13.tsv")
exec(compile(replication, str(source), "exec"))
trajectories()
for T in types:
    pairs = []
    for i in (1,2,3):
        path = f"trajectory{i}.tsv"
        ts = {a: [float(r[5]) for r in rows(path, "time") if r[1] == T and r[4] == a] for a in arms}
        print("process", T, path, "fixed/atomic", ratios(ts["fixed"],ts["atomic"]))
        pairs.extend(v/w for v,w in zip(ts["fixed"],ts["atomic"],strict=True))
    assert len(pairs) == 36
    print(T,"36 paired windows fixed/atomic",median(pairs))
