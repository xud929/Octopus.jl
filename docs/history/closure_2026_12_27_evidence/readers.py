"""Run from the root with PYTHONPATH=validation python3 -B readers.py [baseline].
Use disposable copies of the two real U2 cases. Compare valid records before
and after by hashing the entire canonical report, including all floats.
"""
import copy
import hashlib
import json
from pathlib import Path
import re
import shutil
import sys
import tempfile
import tomllib

import api_migration_compare as api
import turn_value_preservation as tv

capture = Path("result/evidence_store/numerical_2026_12_26/capture")
src = capture / "baseline/cuda/api"
case = "SpectralPoissonSolver_explicit_Float32_artifact_rank0"
if sys.argv[1:] == ["baseline"]:
    api.self_controls()
    for backend in tv.BACKENDS:
        a, b = [capture / arm / backend / "api" for arm in tv.PASSES]
        for directory in (a, b):
            assert len(tv.api_records(directory, backend)) == 40
        for target in (a, b):
            result = api.compare(a, target, device=a if backend == "cuda" else None)
            assert result["records_compared"] == 40
            print(backend, target.parents[1].name, result["status"],
                  sum(r["physics_accepted"] for r in result["cases"]), "of 40",
                  hashlib.sha256(json.dumps(result, sort_keys=True).encode()).hexdigest())
    sys.exit()

failed = []
def refuse(label, call):
    try:
        result = call()
    except IndexError:
        failed.append(label)
        print(label, "unhandled IndexError")
        return
    except ValueError as exc:
        print(label, "refused", exc)
        return
    if isinstance(result, dict) and result.get("status") == "different":
        row, = result["cases"]
        assert not row["physics_accepted"]
        print(label, "different", row.get("device_rule", {}).get("reason", ""))
        return
    failed.append(label)
    print(label, "ACCEPTED")


with tempfile.TemporaryDirectory() as tmp:
    left, right = (Path(tmp)/n for n in ("left", "right"))
    for d in (left, right):
        d.mkdir()
        for p in src.glob(case + "*"):
            shutil.copyfile(p, d/p.name)
    path = right / (case + ".toml")
    orig = path.read_text()
    value = tomllib.loads(orig)
    config = dict(turns=3, n=1025, repeats=7)
    assert api.compare(left, right, device=left)["status"] == "exact"
    for stage in ("final", "initial"):
        short = f'{stage}_hashes = ["{value[stage + "_hashes"][0]}"]'
        changed, count = re.subn(rf"(?m)^{stage}_hashes = .+$", short, orig)
        assert count == 1
        path.write_text(changed)
        refuse("short " + stage, lambda: api.compare(left, right, device=left))
        refuse("short both " + stage, lambda: api.compare(right, right, device=left))
        refuse("short archive " + stage, lambda: api.compare(left, left, device=right))
    for repeat, replacement in [(6, "[]"), (6, "[1.0, nan, 2.0]"), (6, "[1.0, inf, 2.0]"), (1, "[1.0]")]:
        parts = orig.split("[[controls]]")
        parts[repeat], count = re.subn(r"(?m)^    m100000 = .+$", "    m100000 = " + replacement,
                                      parts[repeat], count=1)
        assert count == 1
        path.write_text("[[controls]]".join(parts))
        sample = tomllib.loads(path.read_text())
        assert sample["controls"][repeat-1]["split"] == bool(repeat % 2)
        label = f"control {repeat} {replacement}"
        refuse(label, lambda: api.compare(left, right, device=left))
        refuse(label + " collector", lambda: tv.api_record(path, sample, "cuda", config))
    for label, change in [
        ("missing series", lambda c: c["outputs"]["moments"]["beam2"].pop("m100000")),
        ("extra series", lambda c: c["outputs"]["moments"]["beam2"].update(extra=[0.,0.,0.])),
        ("missing whole output", lambda c: c.pop("outputs")),
        ("wrong turn", lambda c: c["outputs"]["luminosity"]["ip"].update(turn=[0,0,2])),
        ("short luminosity", lambda c: c["outputs"]["luminosity"]["ip"]["value"].pop()),
    ]:
        sample = copy.deepcopy(value)
        change(sample["controls"][5])
        refuse(label, lambda: api.output_floors(sample))
    for diffs in ([0.0], [0.0, float("nan")], [float("inf"), 0.0]):
        sample = copy.deepcopy(value)
        sample["controls"][5]["differences"] = diffs
        refuse("endpoint " + str(diffs), lambda: api.control_floor(sample))
    assert api.output_floors(value)["/moments/beam1/m100000"] == 3.1741556133719e-13
    shutil.copy(src / "environment_rank0.toml", right)
    parts = orig.split("[[controls]]")
    cut = re.search(r"(?m)^\[\[final_state\]\]", parts[-1]).start()
    path.write_text("[[controls]]".join(parts[:-1]) + parts[-1][cut:])
    refuse("missing last repeat", lambda: api.compare(right, right, device=right))
    print("unexpected accepts or crashes", len(failed))
    assert not failed, failed
