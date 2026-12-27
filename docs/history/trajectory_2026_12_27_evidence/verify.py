"""Read the committed small receipts without a GPU. Python 3.11.
For the independent replay from raw binaries run replay.py first.
"""
from pathlib import Path
from statistics import median
from itertools import product
import csv
import hashlib
import math

here = Path(__file__).resolve().parent
previous = here.parent/"diagnostics_2026_12_27_evidence"
types = ("Float32","Float64")
arms = ("atomic","sorted","fixed")


def rows(path,tag=None):
    with (here/path).open() as f:
        data = list(csv.reader(f,delimiter="\t"))
    return data if tag is None else [r for r in data if r[0]==tag]


def table(path):
    with (here/path).open() as f:
        return list(csv.DictReader(f,delimiter="\t"))


def one(items):
    result, = items
    return result


def ratios(x,y):
    return median(v/w for v,w in zip(x,y,strict=True))


def describe(t):
    assert min(t)>0 and all(math.isfinite(x) for x in t)
    return min(t),median(t),max(t)


def planes():
    p = "planes.tsv"
    frozen = rows(previous/"gpu.tsv","input")
    inputs = rows(p,"inputs")
    assert rows("baseline.tsv","input")==frozen
    assert {tuple(r[1:4]) for r in inputs}==set(product(("api","flat"),types,("indexed","gathered")))
    assert len(inputs)==len(frozen)==8
    assert len(rows(p,"controls"))==4 and len(rows(p,"pileup"))==20
    for r in rows(p,"bias"):
        assert int(r[-3]) in (0,-int(r[1])) and float(r[-1])==0
    assert [int(r[-3]) for r in rows(p,"bias")]==[0,-170667]
    for r in inputs:
        orig = one(s for s in frozen if s[1:4]==r[1:4])
        assert r[7]==orig[-1] and r[4:7]==[orig[6],*orig[4:6]]
        assert int(r[8])==64-max(4,int(r[4])).bit_length()
        for arm in arms:
            row = one(s for s in rows(p,"repeat") if s[1:5]==[*r[1:4],arm])
            assert int(row[5])==32 and all(math.isfinite(float(a)) for a in row[8:17])
            if arm!="atomic":
                assert row[6:8]==["1","1"] and all(float(a)==0 for a in row[8:12])
            if arm=="sorted":
                for path in ("baseline.tsv",previous/"gpu.tsv"):
                    assert row==one(s for s in rows(path,"repeat") if s[1:5]==row[1:5])
        for scope in ("deposit","plane"):
            times = []
            for arm in arms:
                c = one(x for x in rows(p,"clock") if x[1:6]==[*r[1:4],scope,arm])
                t = list(map(float,c[10:]))
                assert len(t)==18 and median(t)==float(c[9]) and c[6]=="16"
                times.append(t)
            print(scope,*r[1:4],"median us",*map(median,times),
                  "fixed/atomic, fixed/sorted",ratios(times[2],times[0]),ratios(times[2],times[1]))
    for T in types:
        for arm in arms:
            q = [x for x in rows(p,"repeat") if x[2]==T and x[4]==arm]
            print("peak error",T,arm,max(float(v) for r in q for v in r[12:16]),"mass",max(float(r[16]) for r in q))
            if arm!="atomic":
                assert len({tuple(r[-2:]) for r in q if r[1]=="flat"})==1
        print("minimum shifted error",T,min(float(r[-1]) for r in rows(p,"shift") if r[2]==T))


def trajectories():
    paths = ("trajectory1.tsv","trajectory2.tsv")
    assert rows(paths[0],"start")==rows(paths[1],"start")
    assert rows(paths[0],"warm")==rows(paths[1],"warm")
    for path in paths:
        assert rows(path)[-1]==["complete","trajectories"]
        assert len(rows(path,"turn"))==576 and len(rows(path,"time"))==72
        assert rows(path,"host")==rows(paths[0],"host")
        assert rows(path,"source")==rows("baseline.tsv","source")
    for T in types:
        times = []
        for arm in arms:
            launches = [one(r for r in rows(p,"warm") if r[1]==T and r[3]==arm) for p in paths]
            for r in launches:
                expected = [0]*12
                i = 4*("atomic","fixed","sorted").index(arm)
                expected[i:i+4] = [54,54,27,27]
                assert list(map(int,r[6:]))==expected
            records = []
            for path in paths:
                run = [r for r in rows(path,"time") if r[1]==T and r[4]==arm]
                assert [int(x[3]) for x in run]==list(range(1,13))
                records.extend(run)
            variants = len({tuple(x[-2:]) for x in records})
            if arm!="atomic":
                assert variants==1
            t = [float(r[5])*1000 for r in records]
            times.append(t)
            device = [int(r[-1]) for p in paths for r in rows(p,"allocation") if r[1]==T and r[3]==arm]
            assert len(device)==2
            print("turn window",T,arm,"distinct",variants,"min/median/max ms",*describe(t),
                  "host median",median(int(r[6]) for r in records),"device",*device,
                  "GC s",sum(float(r[7]) for r in records),"compile s",sum(float(r[8]) for r in records))
        print(T,"fixed/atomic, fixed/sorted",ratios(times[2],times[0]),ratios(times[2],times[1]))
    assert rows("traces.tsv")[-1]==["complete","1152"]
    for T in types:
        for arm in arms+("field",):
            r = [s for s in rows("traces.tsv","exact") if s[1]==T and s[5]==arm]
            assert len(r)==12 and all(int(x[6])==12 for x in r)
            print(T,arm,"variable coordinates/moments/luminosities",
                  *(sum(int(x[k])>1 for x in r if k<9 or x[3]=="beam1") for k in (7,8,9)))
        for a,b in (("atomic","atomic"),("fixed","atomic"),("fixed","sorted")):
            r = [list(map(float,s[7:])) for s in rows("traces.tsv","distance") if s[1]==T and s[5:7]==[a,b]]
            assert len(r)==12 and all(len(x)==8 and all(map(math.isfinite,x)) for x in r)
            print(T,a,b,"max coordinates, mixed moment, fractional luminosity",*map(max,zip(*r)))


def sector():
    ring = table("ring.tsv")
    assert len(ring)==48
    for name in ("ref_refinement","ref_defect"):
        assert max(float(r[name]) for r in ring)<1e-36
        print(name,max(float(r[name]) for r in ring))
    for x in ring:
        if x["nst"]=="8" and float(x["skew"])==0 and x["point"]=="origin":
            assert (float(x["ratio4"])<=1)==(x["arm"]=="compensated")
    for tag in ("","_haswell"):
        costs = table("ring_cost"+tag+".tsv")
        for n in sorted(set(int(r["nst"]) for r in ring)):
            times = []
            for i in (1,2):
                r = [x for x in costs if int(x["nst"])==n and int(x["arm"])==i]
                assert [int(x["repeat"]) for x in r]==list(range(1,15))
                assert len({x["digest"] for x in r})==1
                t = [1e6*float(x["seconds"])/int(x["tours"]) for x in r]
                assert all(float(x["compile"])==0 for x in r)
                times.append(t)
                print("sector"+tag,n,i,"us",*describe(t),"window bytes",median(int(x["bytes"]) for x in r))
            print("sector"+tag,n,"paired ratio",ratios(times[1],times[0]))
    for line in (here/"targets.txt").read_text().splitlines():
        h,name = line.split()
        assert hashlib.sha256((here/name).read_bytes()).hexdigest()==h


planes()
sector()
trajectories()
