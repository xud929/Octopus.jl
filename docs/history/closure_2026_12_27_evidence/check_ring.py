"""Verify both precision grids, compare the previous Float64 table and
report signed derivative errors and paired device costs. Run in this directory.
"""
import csv
import math
from itertools import product
from pathlib import Path
from statistics import median

here = Path(__file__).resolve().parent
def read(name):
    with (here / (name + ".tsv")).open() as file:
        return list(csv.DictReader(file, delimiter="\t"))

def keyed(rows, names):
    out = {tuple(row[k] for k in names.split()): row for row in rows}
    assert len(out) == len(rows)
    return out

def num(row, key):
    x = float(row[key])
    assert math.isfinite(x)
    return x

def report(label, rows, fields):
    for key in fields.split():
        a, b = [[num(r, key) for r in side] for side in zip(*rows)]
        print(label, key, "max", max(a), max(b), "lower/same/higher",
              sum(u>v for u,v in zip(a,b)), sum(u==v for u,v in zip(a,b)), sum(u<v for u,v in zip(a,b)))
        if key.startswith(("ratio", "native")):
            print(label, key, "meet limit of", len(a), *(sum(x<=1 for x in v) for v in (a,b)))

prior = read("../trajectory_2026_12_27_evidence/ring")
grid = sorted({r["nst"] for r in prior}, key=int)
types = ("Float64", "Float32")
arms = ("production", "compensated")
points = ("origin", "offset")
modes = ("plain", "skew")
ring = keyed(read("ring"), "T nst mode point arm")
for r in prior:
    key = ("Float64",r["nst"],modes[int(float(r["skew"])!=0)],r["point"],r["arm"])
    assert all(num(r,k)==num(ring[key],k) for k in ("ratio4","ratio6","jac_error"))
steps = keyed(read("steps"), "T nst mode point arm")
for r in read("../trajectory_2026_12_27_evidence/substeps"):
    key = ("Float64",r["nst"],r["mode"],"origin" if r["point"]=="origin" else "offset",r["variant"])
    assert num(steps[key],"jac_error")==num(r,"jac_max")
gain = keyed(read("gain"), "T nst mode point arm")
params = keyed(read("parameters"), "T nst sign_index point parameter power arm")
for title, table, branches in (
    ("ring",ring,modes), ("steps",steps,("positive","negative","coupled")), ("gain",gain,modes)
):
    assert set(table)==set(product(types,grid,branches,points,arms))
    for T in types:
        pairs = [[table[T,n,m,p,a] for a in arms] for n,m,p in product(grid,branches,points)]
        if table is gain:
            assert all(num(x,"gain_ref")>0 for x,y in pairs if x["point"]=="offset")
            report(T+" gain",pairs,"error refinement")
        else:
            report(T+" "+title,pairs,"jac_error ratio4 ratio6 native4 native6 state_error ref_refinement ref_defect")
            if table is ring:
                for x,y in pairs:
                    if num(y,"jac_error")>num(x,"jac_error"):
                        print("increased",T,x["nst"],x["mode"],x["point"],
                              *(r[k] for r in (x,y) for k in ("imax","jmax","signed_error")))
expected = set()
for T in types:
    for param in ("h","b0","length"):
        for e in (("-8","-9") if T=="Float32" else ("-17","-18")):
            pairs = []
            for n,i,p in product(grid,("1","2"),points):
                keys = [(T,n,i,p,param,e,a) for a in arms]
                expected.update(keys)
                pairs.append([params[k] for k in keys])
            report(" ".join((T,param,e)),pairs,"error secant_error truncation refinement")
assert set(params)==expected

times = keyed(read("device"),"T nst arm repeat")
samples = keyed(read("points"),"T nst arm point")
assert set(times)==set(product(types,grid,("1","2"),map(str,range(1,17))))
assert set(samples)==set(product(types,grid,("1","2"),("1","2")))
for T in types:
    for n in grid:
        costs = []
        for arm in ("1","2"):
            series = [times[T,n,arm,str(i)] for i in range(1,17)]
            assert len({r["sha256"] for r in series})==1
            assert all((r["particles"],r["threads"])==("32768","128") for r in series)
            ms = [1e3*num(r,"seconds") for r in series]
            assert min(ms)>0
            costs.append(ms)
            print("clock",T,n,arm,"ms",min(ms),median(ms),max(ms),"registers",series[0]["registers"],
                  "max bytes and compile",*(max(num(r,f) for r in series) for f in ("host_bytes","device_bytes","compilation")))
        print("paired ratio",T,n,median(b/a for a,b in zip(*costs)))
    report(T+" device",[[samples[T,n,a,p] for a in ("1","2")] for n,p in product(grid,("1","2"))],
           "gpu_error cpu_error gap")

optics = keyed(read("optics"),"nst mode point arm")
assert set(optics)==set(product(grid,modes,points,arms))
report("Float32 via one_turn_matrix",
       [[optics[n,m,p,a] for a in arms] for n,m,p in product(grid,modes,points)],
       "ratio4 ratio6 jac_error state_error defect refine")
