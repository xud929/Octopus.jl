"""Recompute every moment on the saved inputs, verify both beams and compare
all windows. PYTHONPATH=validation python3 -B replay.py RUN1 RUN2 > traces.tsv
Each RUN directory holds trajectory.tsv and capture/. Python 3.11, NumPy, h5py.
"""
import csv
import hashlib
import importlib.util
import itertools
import sys
import tomllib
from collections import defaultdict
from pathlib import Path

import h5py
import numpy as np
import api_migration_compare as api

here = Path(__file__).resolve().parent
source = here.parent/"numerical_2026_12_26_evidence"/"compare.py"
spec = importlib.util.spec_from_file_location("reduction", source)
hist = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hist)
arms = ("atomic","field","fixed","sorted")
beams = ("beam1","beam2")
turns = tuple(range(3))
fixtures = tuple(itertools.product(("Float32","Float64"), ("SpectralPoissonSolver","SpectralPoissonSolver_explicit")))
runs = tuple(range(1,7))


def inputs(run):
    with (run/"trajectory.tsv").open() as stream:
        rows = list(csv.reader(stream,delimiter="\t"))
    assert rows[-1] == ["complete","trajectories"]
    data = defaultdict(dict)
    for tag,*r in rows:
        if tag not in ("turn","window","loss"):
            continue
        if tag=="loss":
            key = ("_".join(r[:4]),)
            values = r[4:]
        else:
            key = tuple(r[:3])
            values = r[3:]
        assert key not in data[tag]
        data[tag][key] = values
    return data


def metadata(h, first, length, ref):
    e = h["execution"]
    assert tuple(e[k][0] for k in ("start_turn","turns","current_turn")) == (first,length,first+length-1)
    assert (e["rng_seed"][0],e["rng_method"][0]) == (123456789,b"philox")
    v = h["turn_values/1"]
    ids = []
    for entry in v.attrs["sources"]:
        data = tomllib.loads(entry)["value"]
        src = dict(zip(data["names"], data["values"], strict=True))
        assert src["seed"]["value"]=="123456789" and src["kind"]["value"]=="white"
        ids.append((src["beam"],src["name"],int(src["rng_id"]["value"])))
    assert sorted(ids)==sorted((b,name,base+b) for b in (1,2) for name,base in (("crab",82000),("rf",83000)))
    for key in ("fields","values"):
        a = v[key][()]
        assert a.shape==(4,length) and np.isfinite(a).all()
        for t in range(length):
            assert ref.setdefault((key,t+first),a[:,t].tobytes())==a[:,t].tobytes()
    l = h["luminosity/ip"]
    assert np.array_equal(l["turns"][()],np.arange(first,first+length))
    lum = l["values"][()]
    assert lum.shape==(length,) and np.all(np.isfinite(lum) & (lum>0))
    assert set(h["losses"])=={"beam_1"}
    loss = h["losses/beam_1"]
    event = dict(zip(loss["column_names"].asstr()[:],loss["data"][:],strict=True))
    assert len(set(event["particle_id"]))==len(event["turn"])==loss.attrs["summary_dead"]
    assert np.all(event["element_id"]==1) and loss.attrs["summary_unattributed"]==0
    assert np.isin(event["turn"],np.arange(first+length)).all()
    return lum,event


def record(run,data,T,case,arm,k,ref):
    label = f"{T}_{case}_{arm}_{k}"
    folder = run/"capture"
    out = {}
    first = 0
    for length in ((3,) if k<=4 else (1,2)):
        h1,h2,k1,k2,*count = data["window"].pop((label,str(first),str(length)))
        assert len(h1)==len(h2)==64 and h1!=h2
        assert ref.setdefault("start",(h1,h2,k1,k2))==(h1,h2,k1,k2)
        assert float(k1)<0 and float(k2)<0
        expected = np.zeros((3,4),int)
        for i in range(4):
            m = 0 if arm=="atomic" or (i>=2 and arm=="field") else 2 if arm=="sorted" else 1
            expected[m,i] = (18 if i<2 else 9)*length
        assert np.array_equal(np.array(count,int),expected.ravel())
        with h5py.File(folder/f"{label}_w{first}.h5","r") as h:
            lum,event = metadata(h,first,length,ref)
            for beam in beams:
                cols = h[f"moments/{beam}"]
                names = cols["column_names"].asstr()[:].tolist()
                assert len(names)==len(set(names))==28 and names[0]=="turn"
                assert cols["data"].shape==(28,length)
                for j in range(length):
                    t = j+first
                    state,live,value = data["turn"].pop((label,beam,str(t)))
                    assert float(value)==lum[j]
                    path = folder/f"{label}_{beam}_{t}.bin"
                    assert hashlib.sha256(path.read_bytes()).hexdigest()==state
                    a = api.arrays(path,T)
                    assert len(a)==6 and all(len(x)==(1025 if beam=="beam1" else 1153) for x in a)
                    mask,m = hist.moments(a,names[1:],hist.tree)
                    dead = np.flatnonzero(np.logical_not(mask))+1
                    lost = event["particle_id"][event["turn"]<=t] if beam=="beam1" else []
                    assert np.array_equal(dead,sorted(lost)) and sum(mask)==int(live)
                    assert np.isnan(np.array(a)[:,dead-1]).all()
                    assert ref.setdefault((beam,t),tuple(dead))==tuple(dead)
                    row = cols["data"][:,j]
                    assert np.isfinite(row).all() and np.array_equal(row,[t]+[m[c] for c in names[1:]])
                    assert ref.setdefault("names",names)==names
                    out[beam,t] = (state,np.array(a)[:,mask],row[1:],lum[j])
        first += length
    assert len(out)==6
    assert tuple(map(int,data["loss"].pop((label,))))==tuple(len(ref[b,2]) for b in beams)
    return out


def report(T,case,values):
    for beam,t in itertools.product(beams,turns):
        s = {arm:[v[beam,t] for v in records] for arm,records in values.items()}
        for arm,allrows in s.items():
            variants = tuple(len({r[i] if i==0 else r[i].tobytes() for r in allrows}) for i in (0,2,3))
            if arm!="atomic":
                assert variants[:2]==(1,1)
            if arm in ("fixed","sorted"):
                assert variants[2]==1
            if arm=="field":
                assert allrows[0][0]==s["fixed"][0][0]
            print("exact",T,case,beam,t,arm,len(allrows),*variants,allrows[0][0],
                  hashlib.sha256(allrows[0][2].tobytes()).hexdigest(),allrows[0][3],sep="\t")
        # Absolute component maxima over surviving particles and all repeats.
        # Luminosity is fractional, the moment columns mix physical units.
        for left,right in (("atomic","atomic"),("fixed","atomic"),("fixed","sorted")):
            ref = s[right][0]
            points = s[right]
            if left!="atomic":
                ref = s[left][0]
            dx = np.max([np.max(abs(r[1]-ref[1]),axis=1) for r in points],axis=0)
            dm = max(np.max(abs(r[2]-ref[2])) for r in points)
            dl = max(abs(r[3]-ref[3])/ref[3] for r in points)
            print("distance",T,case,beam,t,left,right,*dx,dm,dl,sep="\t")


def main():
    folders = [Path(p) for p in sys.argv[1:]]
    assert len(folders)==2 and not folders[0].samefile(folders[1])
    results = [(p,inputs(p)) for p in folders]
    for T,case in fixtures:
        ref = {}
        v = {a:[record(p,data,T,case,a,k,ref) for p,data in results for k in runs] for a in arms}
        print("fixture",T,case,*ref["start"],*[len(ref[b,t]) for b in beams for t in turns],sep="\t")
        report(T,case,v)
    assert all(not vals for _,d in results for vals in d.values())
    print("complete",len(results)*len(fixtures)*len(arms)*len(runs)*len(beams)*len(turns),sep="\t")


if __name__=="__main__":
    main()
