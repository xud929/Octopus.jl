"""Run python3 -B device.py PIC_DIRECTORY [INTAKE_READER] on the CUDA run in the audit.

Measure actual PIC control floors. Change one repeat in a disposable
copy and check that the reader still uses the measured floor verdict.
The identical primary data isolate the classification of the repeats.
"""
import json
import math
from pathlib import Path
import re
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import tomllib

sys.path.insert(0, str(Path.cwd() / "validation"))
import api_migration_compare as api
import turn_value_preservation as tv

base = Path(sys.argv[1])
extra = sys.argv[2:]
env, = api.environments(base)
cfg = env["config"]
assert (cfg["backend"], cfg["case"], cfg["precision"], cfg["mode"]) == ("cuda", "PICPoissonSolver", "32", "numerics")
assert (cfg["n"], cfg["turns"], cfg["repeats"], cfg["route"]) == ("1025", "3", "4", "explicit")
assert env["cuda"] and env["device"] != "inactive" and (env["rank"], env["ranks"], env["threads"]) == (0, 1, 4)
assert env["driver_sha256"] == tv.sha(Path("validation/api_migration_preservation.jl"))
assert env["manifest_sha256"] == tv.sha(Path("Manifest.toml"))
cases = api.records(base)
assert len(cases) == 2
name, = [n for n, (_, r) in cases.items() if r["output"]]
summary = dict(environment={k: env[k] for k in ("julia", "device", "threads", "driver_sha256", "manifest_sha256")},
               controls={}, comparisons={})
for n, (path, r) in cases.items():
    tv.api_record(path, r, "cuda", cfg)
    summary["controls"][n] = dict(record=tv.sha(path), final=r["final_hashes"],
                                   differences=[c["differences"] for c in r["controls"]])
record = cases[name][1]
floor = max(x for c in record["controls"] for x in c["differences"])
assert floor > 0, "this run did not exercise a positive floor"


def verdict(reader, target):
    command = [sys.executable, "-B", reader, base, target, "--device-floors", base]
    result = subprocess.run(command, capture_output=True, text=True, check=True)
    if result.stderr:
        raise RuntimeError(result.stderr)
    report = json.loads(result.stdout)
    assert report["exit_code"] == 0 and report["records_compared"] == 2
    row, = [row for row in report["cases"] if row["case"] == name]
    return report["status"], row["device_rule"]


with TemporaryDirectory() as directory:
    target = Path(directory)
    for p in base.iterdir():
        if p.suffix in (".bin", ".toml", ".txt"):
            shutil.copyfile(p, target / p.name)
    text = (base / name).read_text()
    blocks = text.split("[[controls]]")
    assert len(blocks) == 5
    for i, label in enumerate(("clean", "split", "whole")):
        parts = blocks.copy()
        if i:
            match = re.search(r"(?m)^ *m100000 = \[([^,]+),", parts[i])
            old = float(match[1])
            new = math.nextafter(old, math.inf)
            parts[i] = parts[i][:match.start(1)] + repr(new) + parts[i][match.end(1):]
            (target / name).write_text("[[controls]]".join(parts))
            updated = tomllib.loads((target / name).read_text())["controls"][i-1]
            assert updated["split"] is (i == 1) and updated["outputs"]["moments"]["beam1"]["m100000"][0] == new
        status, rule = verdict(api.__file__, target)
        assert rule["accepted"] and rule["class"] == "non_deterministic" and rule["F_r"] == floor
        assert rule["factor"] == 2. and rule["final_ratio"] == 0 and rule["outputs_accepted"]
        assert status == ("within_device_floors" if i else "exact")
        if extra:
            previous, original = verdict(extra[0], target)
            assert previous == "exact" and api.same(original, rule)
        summary["comparisons"][label] = dict(status=status, F_r=floor, accepted=rule["accepted"],
                                              reported_leaves=len(rule["outputs"]))
        if i:
            summary["comparisons"][label].update(old=old, new=new)
print(json.dumps(summary, sort_keys=True, indent=2))
