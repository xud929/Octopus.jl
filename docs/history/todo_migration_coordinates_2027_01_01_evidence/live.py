"""Run python3 -B live.py RUN ORIGINAL_READER for each Julia run in the audit.

Compare CLI verdicts on genuine inputs and on a disposable copy of the
last rank. The first two arguments are paths. Only summaries are printed.
"""
from hashlib import sha256
import json
from pathlib import Path
import shutil
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory
import tomllib

if not __debug__:
    raise SystemExit("run the harness with assertions enabled")
root, original = map(Path, sys.argv[1:])
current = Path("validation/api_migration_compare.py")
environments = [tomllib.loads(p.read_text()) for p in sorted(root.glob("environment_rank*.toml"))]
cfg = environments[0]["config"]
backend = cfg["backend"]
ranks = 2 if backend == "mpi" else 1
assert len(environments) == ranks
for rank, env in enumerate(environments):
    assert (env["rank"], env["ranks"], env["threads"], env["config"]) == (rank, ranks, 4, cfg)
    assert env["manifest_sha256"] == sha256(Path("Manifest.toml").read_bytes()).hexdigest()
    assert env["driver_sha256"] == sha256(Path("validation/api_migration_preservation.jl").read_bytes()).hexdigest()
    assert env["cuda"] is (backend == "cuda")
print(backend, cfg["case"], cfg["precision"], cfg["mode"], cfg["route"], cfg["turns"], cfg["repeats"],
      ranks, env["threads"], env["blas_threads"], env["fftw_threads"], env["julia"], env["device"])
print("driver", env["driver_sha256"], "manifest", env["manifest_sha256"])


def verdict(tool, left, right, archive=None, *options, optimize=False):
    cmd = [sys.executable, *(["-O"] if optimize else []), "-B", tool, left, right, *options]
    if archive:
        cmd.extend(["--device-floors", archive])
    p = subprocess.run(cmd, text=True, capture_output=True)
    assert not p.stderr, p.stderr
    result = json.loads(p.stdout)
    assert p.returncode == result["exit_code"]
    assert result["records_compared"] == (2 * ranks * (2 if cfg["precision"] == "both" else 1))
    assert result["configuration_status"] == "exact"
    return result


for archive in (None, root):
    before, after = [verdict(tool, root, root, archive) for tool in (original, current)]
    assert before["status"] == after["status"] == "exact"
    assert before["exit_code"] == after["exit_code"] == 0
    for row in after["cases"]:
        for name, hashes in row["files"].items():
            if archive and name.endswith((".toml", ".bin")):
                assert hashes.pop("archive") == hashes["old"] == hashes["new"]
    assert before["cases"] == after["cases"]

for row in after["cases"]:
    path = root / row["case"]
    record = tomllib.loads(path.read_text())
    rank = int(path.stem.split("_rank")[-1])
    counts = [s["local_n"] for s in record["initial_state"]]
    truth = [s["global_n"] for s in record["initial_state"]]
    assert counts == [(rank+1)*n//ranks - rank*n//ranks for n in truth]
    assert [s["local_n"] for s in record["final_state"]] == counts
    assert [s["particles"] for s in record["losses"]] == counts
    assert len(row["coordinates"]) == 2 * len(counts)
    assert len(record["controls"]) == int(cfg["repeats"])
    if backend == "mpi":
        comm, = [r["values"] for r in record["receipts"] if r["consumer"] == "multi_process_communicator"]
        assert (comm["resolved_by"], comm["nranks"], comm["rank"], comm["shard"], comm["threads"]) == (
            "mpi_communicator", ranks, rank, "balanced", 4)
        assert comm["chunk_aligned"] and any(r["consumer"] == "multi_process_collective" for r in record["receipts"])
    if backend != "cuda":
        policy = record["policy_control"]
        assert (policy["requested"], policy["counterfactual"], policy["status"]) == (4, 3, "consumed")
        assert policy["moved"] == [{"workers": 4, "receipts": 18 if backend == "mpi" else 3}]
    print(row["case"], counts, truth, "live", [s["live"] for s in record["losses"]], "floor", row["device_rule"]["F_r"])
    for name, hashes in sorted(row["files"].items()):
        assert hashes["old"] == sha256((root / name).read_bytes()).hexdigest()
        print(hashes["old"], name)

# Shorten just the last component of the last beam on the last rank.
case = sorted(root.glob(f"*_artifact_rank{ranks-1}.toml"))[-1]
text = case.read_text()
record = tomllib.loads(text)
i = len(record["final_state"])
n = record["final_state"][-1]["local_n"]
width = 4 if record["precision"] == "Float32" else 8
filename = f"{case.stem}_final_{i}.bin"
raw = (root / filename).read_bytes()
last = 5 * (8 + width*n)
assert len(raw) == 6 * (8 + width*n) and struct.unpack_from("<q", raw, last) == (n,)
short = raw[:last] + struct.pack("<q", n-1) + raw[last+8:-width]
digest = sha256(short).hexdigest()
with TemporaryDirectory() as work:
    copy = Path(work)
    for p in root.iterdir():
        if p.suffix in (".toml", ".txt", ".bin"):
            shutil.copyfile(p, copy / p.name)
    (copy / filename).write_bytes(short)
    (copy / case.name).write_text(text.replace(sha256(raw).hexdigest(), digest))
    assert tomllib.loads((copy / case.name).read_text())["final_hashes"][-1] == digest
    print("changed", filename, n, n-1, digest)
    for label, a, b, device, sides, options in (
        ("pair", copy, copy, None, ["new", "old"], []),
        ("device", copy, copy, root, ["new", "old"], []),
        ("archive", root, root, copy, ["archive"], []),
        ("report", copy, copy, root, ["new", "old"], ["--report-only"]),
        ("relax", copy, copy, root, ["new", "old"], ["--allow-configuration-differences"]),
        ("optimized", root, copy, root, ["new"], []),
    ):
        old, new = [verdict(t, a, b, device, *options, optimize=label == "optimized") for t in (original, current)]
        assert old["status"] == ("within_device_floors" if label == "optimized" and backend == "cuda"
                                 else "different" if label == "optimized" else "exact")
        assert new["status"] == new["physics_status"] == "different"
        assert new["exit_code"] == int(label != "report")
        bad, = [r for r in new["cases"] if not r["physics_accepted"]]
        assert bad["case"] == case.name
        if device:
            assert bad["device_rule"]["class"] == "invalid"
        failure, = [c for c in bad["coordinates"] if not c["exact"]]
        assert (failure["stage"], failure["beam"]) == ("final", i)
        assert sorted(failure["invalid"]) == sides
        for side in sides:
            assert bad["files"][filename][side] == digest
            assert f"coordinate 6 has length {n-1}, expected local_n={n}" == failure["invalid"][side]
        print(label, old["status"], old["exit_code"], "->", new["status"], new["exit_code"], *sides)
