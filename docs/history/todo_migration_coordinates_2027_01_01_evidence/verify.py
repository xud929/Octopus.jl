"""Run from the project root with Python 3.11+ and -B. No Julia or device needed.

Use stage-0 TOML and disposable binary files. The captured CPU record has
two beams, 257 and 385 particles. Vary just the coordinate coverage and
corresponding digests. The archive's positive floor is synthetic.
"""
import csv
import math
from hashlib import sha256
from io import StringIO
from pathlib import Path
import struct
import sys
import tarfile
from tempfile import TemporaryDirectory
import tomllib

sys.path.insert(0, str(Path.cwd() / "validation"))
import api_migration_compare as api
import turn_value_distances as distances

HISTORY = Path("docs/history")
SOURCE = HISTORY / "audit_api_migration_stage0_2026_12_01_evidence/corrections_2026_12_01/green_runs_records.tar.gz"
STEM = "PICPoissonSolver_Float64_bare_rank0"
with tarfile.open(SOURCE) as archive:
    TEXT = archive.extractfile(f"all_t4/{STEM}.toml").read().decode()
    COMPILED = archive.extractfile(f"all_t4/{STEM}_compiled.txt").read()
RECORD = tomllib.loads(TEXT)


def fixture(root, edited=None, counts=(), *, zero=False, floor=False, corrupt=None):
    root.mkdir(exist_ok=True)
    text = TEXT
    if floor:
        text = text.replace("differences = [0.0, 0.0]", "differences = [1e-10, 0.0]")
    if zero:
        # Synthetic empty shard of just the first beam. global_n stays positive.
        text = text.replace("local_n = 257", "local_n = 0")
    for stage in ("initial", "final"):
        for i, state in enumerate(RECORD[stage + "_state"], 1):
            n = state["local_n"]
            assert n == (257, 385)[i-1]
            ns = [0 if zero and i == 1 else n] * 6
            if edited == (stage, i):
                ns = counts
            raw = b"".join(struct.pack("<q", k) + struct.pack("<d", j) * k for j, k in enumerate(ns))
            if edited == (stage, i) and corrupt:
                raw = corrupt(raw)
            (root / f"{STEM}_{stage}_{i}.bin").write_bytes(raw)
            old = RECORD[stage + "_hashes"][i-1]
            assert text.count(old) >= 2
            text = text.replace(old, sha256(raw).hexdigest())
    (root / f"{STEM}.toml").write_text(text)
    (root / f"{STEM}_compiled.txt").write_bytes(COMPILED)
    return root


def check(left, right, archive=None, *, bad=None, sides=(), reason="local_n"):
    report = api.compare(left, right, device=archive)
    row, = report["cases"]
    assert report["configuration_status"] == "exact" and row["compiled"]["equal"]
    good = bad is None
    assert report["status"] == ("exact" if good else "different"), (bad, sides, report["status"])
    assert row["physics_accepted"] is row["physics_exact"] is row["exact"] is good
    assert len(row["coordinates"]) == 4
    if archive:
        rule = row["device_rule"]
        assert rule["accepted"] is good
        if good:
            assert rule["F_r"] == (1e-10 if archive.name == "positive" else 0.)
        else:
            assert rule["class"] == "invalid" and reason in rule["reason"]
    if good:
        assert all(c["exact"] and c["max_abs_difference"] == 0 for c in row["coordinates"])
        return
    failed, = [c for c in row["coordinates"] if not c["exact"]]
    assert (failed["stage"], failed["beam"]) == bad and "max_abs_difference" not in failed
    assert set(failed["invalid"]) == set(sides), failed
    filename = f"{STEM}_{bad[0]}_{bad[1]}.bin"
    for side in sides:
        assert reason in failed["invalid"][side], failed
        root = dict(old=left, new=right, archive=archive)[side]
        actual = sha256((root / filename).read_bytes()).hexdigest()
        assert row["files"][filename][side] == actual
        data = tomllib.loads((root / f"{STEM}.toml").read_text())
        assert data[bad[0] + "_hashes"][bad[1]-1] == actual


def coverage(tmp):
    intact = fixture(tmp / "intact")
    positive = fixture(tmp / "positive", floor=True)
    empty = fixture(tmp / "empty", zero=True)
    bad = tmp / "bad"
    for control in (intact, empty):
        for device in (None, control):
            check(control, control, device)
    check(intact, intact, positive)
    for stage in ("initial", "final"):
        for i, state in enumerate(RECORD[stage + "_state"], 1):
            key = stage, i
            n = state["local_n"]
            patterns = [[n-1]*6, [0]*6, [n+1]*6, [n+1,n-1]+[n]*4]
            for j in range(6):
                ns = [n]*6
                ns[j] -= 1
                patterns.append(ns)
            for counts in patterns:
                fixture(bad, key, counts)
                for device in (None, intact, positive):
                    check(bad, bad, device, bad=key, sides=("old", "new"))
                check(intact, intact, bad, bad=key, sides=("archive",))
            for device in (None, intact, positive):
                check(bad, intact, device, bad=key, sides=("old",))
                check(intact, bad, device, bad=key, sides=("new",))
            fixture(bad, key, [0]*6, floor=True)
            check(intact, intact, bad, bad=key, sides=("archive",))
    print("Both endpoints, unequal beams, all six components, empty shard and both device classes checked")


def malformed(tmp):
    key = ("final", 2)
    bad = tmp / "bad"
    for corrupt in (lambda b: b[:-1], lambda b: b + bytes(8), lambda b: b[:2],
                    lambda b: struct.pack("<q", -1) + b[8:]):
        fixture(bad, key, [385]*6, corrupt=corrupt)
        check(bad, bad, bad=key, sides=("old", "new"), reason="coordinate")
    fixture(bad)
    path = bad / f"{STEM}.toml"
    text = path.read_text()
    for stage in ("initial", "final"):
        prefix, section = text.split("[[" + stage + "_state]]", 1)
        for count in ("", "local_n = true", "local_n = -1", "local_n = 385.0", "local_n = 384"):
            path.write_text(prefix + "[[" + stage + "_state]]" + section.replace("local_n = 385", count, 1))
            check(bad, bad, bad=(stage, 2), sides=("old", "new"))
    path.write_text(text.replace('precision = "Float64"', 'precision = "unknown"'))
    row, = api.compare(bad, bad)["cases"]
    assert not row["physics_accepted"]
    assert all("unsupported coordinate precision" in c["invalid"]["old"] for c in row["coordinates"])
    path.write_text(text)
    # Each file can be correct in isolation yet belong to a different partition.
    row, = api.compare(bad, tmp / "empty", device=tmp / "positive")["cases"]
    assert row["device_rule"]["class"] == "invalid"
    assert [c["stage"] for c in row["coordinates"] if "pair" in c.get("invalid", {})] == ["initial", "final"]
    filename = f"{STEM}_final_2.bin"
    # An incorrect hash or absent file on the archive must also fail.
    payload = bad / filename
    payload.write_bytes(bytes(len(payload.read_bytes())))
    for reason in ("hash", "missing"):
        result = api.compare(tmp / "intact", tmp / "intact", device=bad)
        row, = result["cases"]
        assert result["status"] == "different" and not row["physics_accepted"]
        assert reason in row["coordinates"][-1]["invalid"]["archive"]
        if reason == "hash":
            payload.unlink()
    print("Malformed framing, bad counts, stale digest and missing archive file refused")


def boundary(tmp):
    key = "final", 2
    for step in (2e-10, math.nextafter(2e-10, math.inf)):
        def shift(data):
            return data[:8] + struct.pack("<d", step) + data[16:]
        target = fixture(tmp / "target", key, [385]*6, corrupt=shift)
        report = api.compare(tmp / "intact", target, device=tmp / "positive")
        rule = report["cases"][0]["device_rule"]
        assert rule["final_max_abs_difference"] == step and rule["factor"] == 2.
        assert report["status"] == ("within_device_floors" if step == 2e-10 else "different")
        print(step, report["status"])


def sibling(tmp):
    # Exercise the distance reader's API loop only. Use forty names for
    # the same bare fixture to reach its roster guard without bulk data.
    folder = fixture(tmp / "sibling")
    paths = list(folder.iterdir())
    for j in range(39):
        for p in paths:
            (folder / f"copy{j}_{p.name}").write_bytes(p.read_bytes())
    sink = csv.writer(StringIO())
    def compare():
        return distances.compare_api(folder, folder, "synthetic", "cpu", sink, sink, sink)
    assert compare()
    fixture(folder, ("final", 2), [385]*5 + [384])
    try:
        compare()
    except ValueError as error:
        assert "local_n" in str(error), error
    else:
        raise AssertionError("distance reader accepted a short sixth component")
    print("Distance reader refused a short sixth component")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("run the verifier with Python assertions enabled")
    with TemporaryDirectory() as work:
        coverage(Path(work))
        malformed(Path(work))
        boundary(Path(work))
        sibling(Path(work))
    api.self_controls()
    print("OCT-MIGRATION-COORDINATES verified")
