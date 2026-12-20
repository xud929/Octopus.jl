"""Independent archive checks from RV0. Run at project root with the evidence directory as argument.
The instrument TOML supplies the API settings. Check shapes, series and control outputs independently.
Requires Python 3.11+, NumPy and h5py. Use normal Python with assertions enabled.
"""
import hashlib, math, pathlib, sys, tomllib
from collections import Counter
from hashlib import sha256
import h5py
import numpy as np

sys.path.insert(0, "validation")
import turn_value_preservation as t

if not __debug__:
    raise RuntimeError("These checks need assertions")
r = pathlib.Path(sys.argv[1]).resolve()
backends = list(t.BACKENDS)
series_by_backend = {}

for leg, b in [(leg, b) for leg in ("baseline", "repeat") for b in backends]:
    f = r / leg / b / "fixtures"
    pairs = t.fixtures(f, b)
    series_by_backend[leg, b] = {}
    for p in sorted(f.rglob("*.h5")):
        crab = p.name.startswith("crab_noise")
        case = "crab." + p.name.split("_")[2] if crab else p.stem
        typ = np.float64 if crab else np.dtype(case.split(".")[1].lower()).type
        coord = np.fromfile(f / (case + ".bin"), dtype=typ)
        assert len(coord) == 6 * int(pairs[case + ".particles"]) and np.all(np.isfinite(coord))
        with h5py.File(p, "r") as h:
            assert len(h["turn_modulation"]) == 1
            elems = h["turn_modulation/1"]
            assert len(elems) == (2 if crab else 1)
            for j in range(1, len(elems) + 1):
                key = case + ((".tccb" if j == 1 else ".tcca") if crab else "")
                e = elems[str(j)]
                ser = e["series"]
                names = list(ser.attrs["columns"])
                assert ser.shape == ((4 if crab else 1), 128) and ser.dtype == np.float64
                assert int(ser.attrs["first_turn"]) == 0 and int(ser.attrs["turns"]) == 128
                assert len(names) == len(set(names)) == ser.shape[0]
                for i, name in enumerate(names):
                    v = ser[i]
                    assert np.isfinite(v).all() and np.ptp(v) > 0
                    sha = hashlib.sha256(v.tobytes()).hexdigest()
                    assert pairs[f"{key}.{name}.series_sha256"] == sha
                    assert f"{key}.{name}" not in series_by_backend[leg, b]
                    series_by_backend[leg, b][f"{key}.{name}"] = sha
                    if not crab:
                        nominal = typ(e[name].attrs["nominal_strength"])
                        supp = (typ(1) + v.astype(typ)) * nominal
                        got = np.array([typ(x) for x in pairs[f"{case}.strengths"].split(",")])
                        assert supp.tobytes() == got.tobytes()
        print("fixture", b, case, len(coord) // 6)
    if b == "cpu":
        assert pairs["strong.passes"] == "20" and pairs["strong.turns"] == "3"
        for i in (1, 2):
            arr = np.fromfile(f / f"strong.beam{i}.bin", dtype=np.float64)
            assert len(arr) == 384 and np.isfinite(arr).all()
    print(
        "nseries", len(series_by_backend[leg, b]), "unique", len(set(series_by_backend[leg, b].values()))
    )
    sums = {}
    n = 0
    for p in sorted((r / leg / b / "ramp").glob("*_split*.toml")):
        with p.open("rb") as f:
            a = tomllib.load(f)
        typ = np.dtype(a["precision"].lower())
        assert typ in (np.float32, np.float64)

        def digest(coords):
            x = np.array(coords, dtype=typ)
            assert x.shape == (6, 257) and np.all(np.isfinite(x))
            return hashlib.sha256(x.tobytes()).hexdigest()

        assert digest(a["initial"]) == a["initial_digest"]
        n += 1
        first = 0
        windows = [rec for rec in a["receipts"] if rec["consumer"] == "reference_ramp"]
        assert len(windows) == len(a["rows"])
        if b == "cpu":
            workers = [rec["values"] for rec in a["receipts"] if rec["consumer"] == "cpu_logical_workers"]
            assert workers and set(workers) == {"(workers = 1, pool_threads = 4)"}, (p, set(workers))
        for row, rec in zip(a["rows"], windows):
            n += 1
            assert row["digest"] == digest(row["coordinates"])
            last = row["next_turn"]
            assert f"first_turn = {first}, turns = {last-first}," in rec["values"]
            de = 0 if a["flat"] else 1e5
            assert row["entrance_E0"] == 2.5e9 + de * first and row["exit_E0"] == 2.5e9 + de * last
            first = last
        assert first == 6
        sums.setdefault((a["case"], a["precision"], a["flat"]), set()).add(
            (a["initial_digest"], row["digest"])
        )
    assert len(sums) == 20 and n == 180 and all(len(v) == 1 for v in sums.values())
    print("ramp", leg, b, n)
ref = series_by_backend["baseline", "cpu"]
assert len(set(ref.values())) == 34 and all(arm == ref for arm in series_by_backend.values())
print("All 34 CPU / CUDA series identical across both passes")

seen = {}
for leg in t.PASSES:
    for backend in backends:
        d = r / leg / backend / "api"
        env = t.environment(d, backend)
        cases = {"ws_derived", "ws_explicit"} | {
            s + tail for s in env["solvers"] for tail in ("", "_explicit")
        }
        keys = {
            f"{case}_{typ}_{mode}_rank0.toml"
            for case in cases
            for typ in ("Float32", "Float64")
            for mode in ("bare", "artifact")
        }
        counts = Counter()
        for p in sorted(d.glob("*_rank0.toml")):
            if p.stem == "environment_rank0":
                continue
            counts["cases"] += 1
            keys.remove(p.name)
            with p.open("rb") as f:
                a = tomllib.load(f)
            mode = "artifact" if a["output"] else "bare"
            assert p.stem == f"{a['case']}_{a['precision']}_{mode}_rank0"
            nbeam = 1 if a["case"].startswith("ws_") else 2
            assert a["turns"] == a["next_turn"] == 3
            recs = [s for s in a["receipts"] if s["consumer"] == "turn_modulation"]
            assert len(recs) == 1
            rec = recs[0]["values"]
            assert (rec["first_turn"], rec["turns"], len(rec["elements"])) == (0, 3, 2 * nbeam)
            outs = [s for s in a["receipts"] if s["consumer"] == "run_artifact_output"]
            assert len(outs) == int(a["output"])
            if a["output"]:
                assert outs[0]["values"]["record_turn_modulation"] and outs[0]["values"]["recording"]
            if nbeam == 1:
                sc = [
                    s["values"]["elements"][0]["form"]
                    for s in a["receipts"]
                    if s["consumer"] == "strong_beam_scale"
                ]
                assert set(sc) == ({"explicit"} if a["case"].endswith("_explicit") else {"physics"})
            else:
                sc = [s["values"] for s in a["receipts"] if s["consumer"] == "solver_runtime"]
                assert sc and all(s["solver"] == a["case"].removesuffix("_explicit") for s in sc)
                assert all(
                    (s["configuration"]["kbb1"] != "nothing") == a["case"].endswith("_explicit")
                    for s in sc
                )
            for stage in ("initial", "final"):
                hs = a[stage + "_hashes"]
                ss = a[stage + "_state"]
                assert len(hs) == len(ss) == nbeam
                for i, (h, s) in enumerate(zip(hs, ss)):
                    n = 1025 + i * 128
                    assert s["coordinate_type"] == a["precision"] and s["local_n"] == s["global_n"] == n
                    b = (d / f"{p.stem}_{stage}_{i+1}.bin").read_bytes()
                    assert h == sha256(b).hexdigest()
                    x = np.frombuffer(
                        b, dtype=[("n", "<i8"), ("values", np.dtype(s["coordinate_type"].lower()), (n,))]
                    )
                    assert x.shape == (6,) and np.all(x["n"] == n)
                    dead = a["losses"][i]["dead"] if stage == "final" else 0
                    assert (
                        np.sum(np.isnan(x["values"]).all(axis=0)) == dead
                        and np.sum(np.isfinite(x["values"]).all(axis=0)) == n - dead
                    )
                    counts["beams"] += 1
            assert len(a["controls"]) == 7
            for idx, c in enumerate(a["controls"], 1):
                assert (
                    c["repeat"] == idx
                    and c["split"] == bool(idx % 2)
                    and c["next_turn"] == 3
                    and c["initial_digests"] == a["initial_hashes"]
                )
                assert len(c["digests"]) == len(c["differences"]) == nbeam
                for di, x, y in zip(c["differences"], c["digests"], a["final_hashes"]):
                    assert math.isfinite(di) and di >= 0 and (x == y) == (di == 0)
                counts["controls"] += 1
            if t.api.control_floor(a) > 0:
                counts["variable"] += 1
                assert backend == "cuda" and not a["case"].startswith(("ws_", "GaussianPoissonSolver"))
            for item in [a, *a["controls"]]:
                o = item["outputs"]
                if not a["output"]:
                    assert o == "nothing"
                    continue
                start = int(item.get("split", False))
                ex = o["execution"]
                assert (
                    ex["start_turn"],
                    ex["turns"],
                    ex["current_turn"],
                    ex["rng_seed"],
                    ex["rng_method"],
                ) == ([start], [3 - start], [2], [123456789], ["philox"])
                elm = o["turn_modulation"][0]["elements"]
                assert len(o["turn_modulation"]) == 1 and len(elm) == 2 * nbeam
                for j, (e, rc) in enumerate(zip(elm, rec["elements"])):
                    assert (e["beam"], e["element"], e["first_turn"], e["turns"]) == (
                        rc["beam"],
                        rc["element"],
                        start,
                        3 - start,
                    )
                    assert len(e["slots"]) == len(rc["slots"]) == 1
                    s = e["slots"][0]
                    assert rc["slots"][0].items() <= s.items()
                    assert len(s["series"]) == 3 - start and all(map(math.isfinite, s["series"]))
                    w = tuple(s["series"])
                    k = (a["precision"], e["beam"], e["element"])
                    if start == 0:
                        seen.setdefault(k, w)
                        counts["main_series" if item is a else "whole_series"] += 1
                    else:
                        counts["split_series"] += 1
                    assert w == seen[k][start:], (k, w, seen[k][start:])
        assert not keys
        print(leg, backend, counts, flush=True)
assert len(set(seen.values())) == 8
print("distinct API series", len(set(seen.values())))
