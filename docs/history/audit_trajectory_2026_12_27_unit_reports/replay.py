"""Verify archived three-turn spectral observers. Read-only. Run at repo root,
PYTHONPATH=validation python3 -B replay.py (Python 3.11, NumPy, h5py).
This replay requires the archived numerical_2026_12_26 data. No CUDA required.
"""
import csv, hashlib, importlib.util, itertools, struct, tomllib
from pathlib import Path
import h5py
import numpy as np
import api_migration_compare as api
import turn_value_preservation as tv

D = Path("result/evidence_store/numerical_2026_12_26")
N = Path("docs/history/numerical_2026_12_26_evidence")
spec = importlib.util.spec_from_file_location("historical", N/"compare.py")
hist = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hist)


def check_group(p, rows, rec):
    """Cross-check each binary and replay all 27 columns in the archived CUDA reduction order."""
    _, case, T, k, *_ = rows[0]
    assert {(r[4], int(r[5])) for r in rows} == set(itertools.product(["beam1", "beam2"], range(3)))
    assert len(rows) == 6
    answers = {}
    with h5py.File(p, "r") as f:
        assert (f["execution/start_turn"][0], f["execution/turns"][0], f["execution/current_turn"][0]) == (0, 3, 2)
        assert (f["execution/rng_seed"][0], f["execution/rng_method"][0]) == (123456789, b"philox")
        for key in ("values", "fields"):
            assert np.array_equal(f[f"turn_values/1/{key}"][()], rec["outputs"]["turn_values"][0][key])
        assert set(f["losses"]) == {"beam_1"}
        loss = f["losses/beam_1"]
        event = dict(zip(loss["column_names"].asstr()[:], loss["data"][:], strict=True))
        assert len(set(event["particle_id"])) == len(event["particle_id"]) == loss.attrs["summary_dead"]
        assert set(event["turn"]) <= {0, 1, 2}
        assert np.all(event["element_id"] == 1) and loss.attrs["summary_unattributed"] == 0
        assert np.array_equal(f["luminosity/ip/turns"][()], [0, 1, 2])
        lum = f["luminosity/ip/values"][()]
        assert np.all(np.isfinite(lum) & (lum > 0))
        for _, c, ty, run, beam, turn, ah, mh, ih, checked in rows:
            assert (case, T, k, checked) == (c, ty, run, "8")
            t, i = int(turn), int(beam[-1]) - 1
            assert ih == rec["initial_hashes"][i]
            points = p.with_name(f"{p.stem}_{beam}_{turn}.bin")
            assert tv.sha(points) == ah
            a = api.arrays(points, T)
            assert all(len(x) == 1025 + 128*i for x in a)
            cols = f[f"moments/{beam}"]
            keys = cols["column_names"].asstr()[:].tolist()
            m = cols["data"][:,t]
            assert len(m) == len(set(keys)) == 28 and keys[0] == "turn" and m[0] == t
            assert hashlib.sha256(struct.pack("<q28d",len(m),*m)).hexdigest() == mh
            mask, replay = hist.moments(a, keys[1:], hist.tree)
            assert np.array_equal([replay[c] for c in keys[1:]], m[1:])
            dead = np.flatnonzero(np.logical_not(mask)) + 1
            assert np.isnan(np.array(a)[:,dead-1]).all()
            lost = event["particle_id"][event["turn"] <= t] if i == 0 else []
            assert np.array_equal(dead, sorted(lost))
            answers[beam,t] = (ah, mh, tuple(dead))
    return answers, tuple(lum)


table = [r for r in csv.reader((N/"spectral.tsv").open(), delimiter="\t") if r[0]=="observer"]
groups = sorted({tuple(r[1:3]) for r in table})
assert len(groups)==4 and len(table)==96
single = D/"capture/baseline/cuda/api"
for case, T in groups:
    path = single/f"{case}_{T}_artifact_rank0.toml"
    rec = tomllib.loads(path.read_text())
    tv.api_record(path, rec, "cuda", dict(turns=3,n=1025,repeats=7))
    assert [r["values"]["turn"] for r in rec["receipts"] if r["consumer"]=="strong_strong_collision"] == [0,1,2]
    schedules = [r["values"] for r in rec["receipts"] if r["consumer"]=="spectral_pair_schedule"]
    assert len(schedules) == 3 and all((s["requested"],s["batch_mode"],s["pairs"]) == ("wavefront","sequential",9) for s in schedules)
    answers, lums = [], []
    for k in range(1,5):
        rows = [r for r in table if r[1:4] == [case,T,str(k)]]
        result, lum = check_group(D/f"spectral1/{case}_{T}_{k}.h5", rows, rec)
        answers.append(result)
        lums.append(lum)
    variants = lambda key,j: len({a[key][j] for a in answers})
    assert all(variants(key,2)==1 for key in result)
    print(case,T,"lost by turn",[len(result["beam1",t][2]) for t in range(3)],
          "distinct (state, moment) by beam and turn",[(variants(key,0),variants(key,1)) for key in sorted(result)],
          "distinct luminosities by turn",[len(set(x)) for x in zip(*lums)])
print("Replayed",len(table)*27,"moments and verified",len(table),"binary states.")

# Verify the actual number and shape of whole-window controls contributing
# to CUDA floors, independently of the standalone comparator.
whole_count, split_count = 0, 0
for side in ("baseline","repeat"):
    paths = sorted((D/f"capture/{side}/cuda/api").glob("Spectral*_artifact_rank0.toml"))
    assert len(paths) == len(groups)
    for p in paths:
        rec = tomllib.loads(p.read_text())
        tv.api_record(p, rec, "cuda", dict(turns=3,n=1025,repeats=7))
        baseline = api.leaves(api.physics_outputs(rec))
        for control in rec["controls"]:
            turns = [1,2] if control["split"] else [0,1,2]
            out = control["outputs"]
            assert out["luminosity"]["ip"]["turn"] == turns
            assert len(out["luminosity"]["ip"]["value"]) == len(turns)
            for beam in ("beam1","beam2"):
                beamout = out["moments"][beam]
                assert beamout["turn"] == turns
                columns = [v for k,v in beamout.items() if k.startswith("m") and k[1:].isdigit()]
                assert len(columns) == 27 and all(len(c) == len(turns) for c in columns)
            if control["split"]:
                split_count += 1
                continue
            leaves = api.leaves(api.physics_outputs(control))
            assert leaves.keys() == baseline.keys()
            assert all(np.isfinite(api.series_difference(leaves[k],baseline[k])) for k in leaves)
            whole_count += 1
print("Complete whole controls",whole_count,"split suffixes",split_count)
