"""Check the grid and print every D10 timing row. Use Python 3.11+."""
from pathlib import Path
import csv
import statistics as stats

root = Path(__file__).resolve().parent

def rows(filename):
    with (root/filename).open() as log:
        for r in csv.DictReader(log, delimiter="\t"):
            yield r

def key(row):
    return row["backend"],row["type"],int(row["length"]),int(row["dynamic"])

def samples(row, name):
    return [int(s) for s in row[name].split(",")]

def summary():
    old = {key(r):r for file in ("before-cpu.tsv","before-cuda.tsv") for r in rows(file)}
    grid = {(b,t,l,k) for b in ("cpu","cuda") for t in ("Float32","Float64")
            for l in (40,130,300) for k in (1,10,50) if k <= l}
    assert grid == old.keys()
    expected = grid | {(b,t,l,k) for b in ("cpu","cuda") for t in ("Float32","Float64")
                       for (l,k) in ((7,6),(8,7))}
    table = list(rows("production.tsv"))
    assert len(expected) == len(table) and expected == set(map(key,table))
    for r in table:
        b,t,l,k = key(r)
        assert int(r["n"]) == (10000 if b == "cpu" else 1000000)
        assert int(r["bytes_per_100"]) == 0
        if key(r) in old:
            pre = old[key(r)]
            for name in ("digest","short_digest"):
                assert pre[name] == r[name], (key(r), name)
        for arm in ("live","plain"):
            assert len(samples(r,arm+"_turns")) == 36
            assert len(samples(r,arm+"_windows")) == len(samples(r,arm+"_singles")) == 6
            assert abs(stats.median(samples(r,arm+"_turns"))-float(r[arm+"_ns"])) <= 1
        share = float(r["host_ns"])*100/float(r["live_ns"])
        assert abs(share-float(r["host_pct"])) < 1e-10
        assert r["target"] == ("diagnostic" if b == "cpu" else "met" if share < 1 else "miss")
    print("backend precision count active host_ns host_pct total_pct short_pct wall_pct target plain_p25_us plain_p75_us live_p25_us live_p75_us")
    for r in table:
        spread = []
        for arm in ("plain","live"):
            q = stats.quantiles(samples(r,arm+"_turns"),n=4,method="inclusive")
            spread += [q[0]/1000,q[2]/1000]
        wall = 100*(stats.median(samples(r,"live_windows"))/stats.median(samples(r,"plain_windows"))-1)
        print(*key(r), *(round(float(r[k]),5) for k in ("host_ns","host_pct","total_pct","short_pct")),
              round(wall,5), r["target"],*(round(x,3) for x in spread))

if __name__ == "__main__":
    summary()
