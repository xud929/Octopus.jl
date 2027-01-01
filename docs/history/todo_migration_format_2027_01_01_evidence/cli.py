"""Run python3 -B cli.py [READER] from the project root, with tomlkit 0.15.

Stage parsed archival values as real TOML in private temporary directories.
Replace unavailable particle bytes with equal six-coordinate fixtures and
update the corresponding hashes. No archived input is modified. Print
every verdict before checking the regression, including on the old reader.
"""
from copy import deepcopy
from hashlib import sha256
import json
from pathlib import Path
import struct
import subprocess
import sys
import tarfile
from tempfile import TemporaryDirectory
import tomllib

import tomlkit

reader = sys.argv[1] if len(sys.argv) > 1 else "validation/api_migration_compare.py"
history = Path("docs/history")
name = "ws_derived_Float64_artifact_rank0.toml"
env = "environment_rank0.toml"
runs = json.loads((history / "deploy_migration_2026_12_30_evidence/records.json").read_text())
archive = history / "audit_api_migration_stage0_2026_12_01_evidence/corrections_2026_12_01/green_runs_records.tar.gz"
with tarfile.open(archive) as t:
    old, identity = [tomllib.loads(t.extractfile("ws/" + f).read().decode()) for f in (name, env)]


def stage(folder, source, environment):
    folder.mkdir()
    row = deepcopy(source)
    for phase, number in (("initial", 1.), ("final", 2.)):
        n = row[phase + "_state"][0]["local_n"]
        raw = (struct.pack("<q", n) + struct.pack("<d", number) * n) * 6
        (folder / (Path(name).stem + "_" + phase + "_1.bin")).write_bytes(raw)
        row[phase + "_hashes"] = [sha256(raw).hexdigest()]
        for c in row["controls"]:
            c["initial_digests" if phase == "initial" else "digests"] = row[phase + "_hashes"]
    for filename, data in ((name, row), (env, environment)):
        if data is not None:
            text = tomlkit.dumps(data)
            assert tomllib.loads(text) == data
            (folder / filename).write_text(text)
    return folder


failures = []


def trial(label, left, right, expected, *flags):
    p = subprocess.run([sys.executable, "-B", reader, left, right, *flags], capture_output=True, text=True)
    data = json.loads(p.stdout)
    row, = data["cases"]
    status = data["status"]
    writers = row.get("control_output_provenance", {})
    bad = sorted(row.get("invalid_artifacts", {}))
    print(label, p.returncode, status, writers, bad, "warnings", len(p.stderr.splitlines()))
    if (p.returncode != data["exit_code"] or p.returncode != int(expected == "different" and "--report-only" not in flags)
            or status != expected or data["configuration_status"] != "exact"
            or row["physics_accepted"] != (expected == "exact")
            or bool(p.stderr) != (label == "missing")):
        failures.append(label)
    if writers:
        assert data["provenance"]["writer_catalogue_sha256"] == sha256(
            Path("validation/reference/api_migration_writers.json").read_bytes()).hexdigest()
        if label == "missing":
            assert all("provenance unavailable" in v for v in row["invalid_artifacts"].values())
        if "--device-floors" in flags and bad:
            assert row["device_rule"]["class"] == "invalid"


with TemporaryDirectory() as tmp:
    root = Path(tmp)
    legacy = stage(root / "legacy", old, identity)
    trial("legacy", legacy, legacy, "exact")
    trial("legacy-device", legacy, legacy, "exact", "--device-floors", legacy)
    for k in ("272301ee", "d03cafae"):
        run = runs[k]
        source, writer = deepcopy(run["records"][name]), run["environment"]
        good = stage(root / k, source, writer)
        trial(k, good, good, "exact")
        trial(k + "-legacy-archive", good, good, "exact", "--device-floors", legacy)
        for item in source["controls"]:
            del item["outputs"]
        a, b = (stage(root / (k + side), source, writer) for side in ("old", "new"))
        trial(k + "-stripped", a, b, "different")
        trial(k + "-device", a, b, "different", "--device-floors", good)
        trial(k + "-archive", good, good, "different", "--device-floors", b)
        trial(k + "-report", a, b, "different", "--report-only")
        trial(k + "-relaxed", a, b, "different", "--allow-configuration-differences")
        missing = stage(root / (k + "missing"), source, None)
        trial("missing", missing, missing, "different")
if failures:
    raise SystemExit("unexpected verdicts: " + ", ".join(failures))
