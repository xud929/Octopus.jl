"""Replay the migration reader with Python 3.11+ and tracked inputs only.

Run python3 -B docs/history/todo_migration_format_2027_01_01_evidence/verify.py
from the project root. Substitute parsed TOML and matching coordinate bytes.
Leave directory selection, environment matching, comparison and verdicts live.
"""
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import struct
import sys
import tarfile
import tomllib
from unittest.mock import patch

sys.path.insert(0, str(Path.cwd() / "validation"))
import api_migration_compare as api

HISTORY = Path("docs/history")
STAGE0 = HISTORY / "audit_api_migration_stage0_2026_12_01_evidence"
RUNS = json.loads((HISTORY / "deploy_migration_2026_12_30_evidence/records.json").read_text())
NAME = "ws_derived_Float64_artifact_rank0.toml"
ENV = "environment_rank0.toml"


def replay(old, new, archive=None, name=NAME, declarations=()):
    binaries, data = {}, {}
    for side, pair in (("old", old), ("new", new), ("archive", archive)):
        if pair is None:
            continue
        record, identities = deepcopy(pair)
        width = 4 if record["precision"] == "Float32" else 8
        for stage in ("initial", "final"):
            hashes = []
            for i, state in enumerate(record[stage + "_state"], 1):
                n = state["local_n"]
                raw = (struct.pack("<q", n) + bytes(width * n)) * 6
                binaries[Path(side) / f"{Path(name).stem}_{stage}_{i}.bin"] = raw
                hashes.append(hashlib.sha256(raw).hexdigest())
            record[stage + "_hashes"] = hashes
            for c in record["controls"]:
                c["initial_digests" if stage == "initial" else "digests"] = hashes
        data[Path(side) / name] = record
        for filename, env in identities.items():
            data[Path(side) / filename] = env

    def glob(root, pattern):
        return [k for k in data if k.parent == root and k.match(pattern)]

    def binary(path):
        return str(path).encode() if path in data else binaries[path]

    with patch.object(Path, "glob", glob), patch.object(Path, "read_text", lambda p: str(p)), \
            patch.object(Path, "read_bytes", binary), patch.object(tomllib, "loads", lambda s: data[Path(s)]):
        return api.compare("old", "new", declarations, device="archive" if archive else None)


def compare(old, new, archive=None, name=NAME, configuration="exact"):
    result = replay(old, new, archive, name)
    row, = result["cases"]
    assert result["configuration_status"] == configuration
    assert row["physics_accepted"] == (result["status"] == "exact"), result["status"]
    return row


def rejected(row, sides, reason):
    assert not row["physics_accepted"] and not row["physics_exact"], ("accepted", sides)
    assert set(row["invalid_artifacts"]) == set(sides), row.get("invalid_artifacts")
    for side in sides:
        assert reason in row["invalid_artifacts"][side], row["invalid_artifacts"]
    if "device_rule" in row:
        assert row["device_rule"]["class"] == "invalid" and not row["device_rule"]["accepted"]


def stripped(run):
    row = deepcopy(run["records"][NAME])
    assert "turn_modulation" in row["outputs"] and len(row["controls"]) == 2
    for c in row["controls"]:
        del c["outputs"]
    return row, {ENV: run["environment"]}


def early():
    for key in ("272301ee", "d03cafae", "362b5f27"):
        run = RUNS[key]
        assert run["environment"]["driver_sha256"] == run["sources"]["validation/api_migration_preservation.jl"]
        cut = stripped(run)
        good = (run["records"][NAME], cut[1])
        assert compare(good, good)["exact"]
        row = compare(cut, deepcopy(cut))
        rejected(row, ["old", "new"], "missing control artifacts")
        assert row["control_output_counts"] == {"old": 0, "new": 0}
        assert row["control_output_provenance"] == {"old": "stage_7_or_later", "new": "stage_7_or_later"}
        for floor in (0., 1e-10):
            for missing in (("old", "new"), ("old",), ("new",), ("archive",)):
                triple = {s: deepcopy(cut if s in missing else good) for s in ("old", "new", "archive")}
                triple["archive"][0]["controls"][0]["differences"][0] = floor
                rejected(compare(**triple), missing, "missing control artifacts")
    # Use two distinct early revisions too. Their unrelated differences must
    # not be the only reason the comparison fails.
    a, b = (stripped(RUNS[k]) for k in ("d03cafae", "362b5f27"))
    rejected(compare(a, b, configuration="different"), ["old", "new"], "missing control artifacts")


def legacy():
    with tarfile.open(STAGE0 / "corrections_2026_12_01/green_runs_records.tar.gz") as t:
        rows = {Path(n): tomllib.loads(t.extractfile(n).read().decode())
                for n in t.getnames() if n.endswith(".toml")}
    roots = [p for p in rows if p.name.endswith("_artifact_rank0.toml")]
    assert len(roots) == 24 and sum(len(rows[p]["controls"]) for p in roots) == 26
    for path in roots:
        record, env = rows[path], rows[path.parent / ENV]
        assert "turn_modulation" in record["outputs"] and all("outputs" not in c for c in record["controls"])
        assert env["rank"] == 0 and int(env["config"]["repeats"]) == len(record["controls"])
        pair = record, {ENV: env}
        row = compare(pair, pair, pair, name=path.name)
        assert row["exact"] and row["device_rule"]["F_r"] == 0.
        assert set(row["control_output_provenance"].values()) == {"pre_stage_7"}
        assert row["control_output_counts"] == {"old": 0, "new": 0}
    record, env = rows[Path("ws") / NAME], rows[Path("ws") / ENV]
    pair = record, {ENV: env}
    assert compare(pair, pair)["exact"]
    # The driver parses these as integers, preserving the request text.
    padded = dict(env, config=dict(env["config"], turns="03", repeats="01"))
    assert compare(pair, (record, {ENV: padded}))["exact"]
    changed = deepcopy(record)
    changed["outputs"]["moments"]["beam1"]["m100000"][0] += 1.
    different = compare(pair, (changed, pair[1]))
    assert not different["physics_accepted"] and different["physics_differences"] == ["outputs"]
    for copy in (STAGE0 / "drivers").glob("*.jl"):
        source = copy.read_bytes()
        if b"function numerical(" in source:
            assert hashlib.sha256(source).hexdigest() == copy.stem
            assert b"control,bs=fixture(T,case,false," in source
            trial = record, {ENV: dict(env, driver_sha256=copy.stem)}
            assert compare(trial, trial)["exact"]
    return pair


def unknown(genuine):
    record, envs = stripped(RUNS["272301ee"])
    env = envs[ENV]
    other = dict(env, rank=1)
    for missing in ({}, {ENV: other}, {"environment_rank1.toml": env},
                    {ENV: dict(env, rank=False)}, {ENV: env, "environment_rank1.toml": env},
                    {ENV: {k: v for k, v in env.items() if k != "driver_sha256"}},
                    {ENV: dict(env, driver_sha256=["bad"])}, {ENV: dict(env, driver_sha256="a"*64)}):
        cut = (record, missing)
        row = compare(cut, cut)
        rejected(row, ["old", "new"], "provenance unavailable")
        assert set(row["control_output_provenance"].values()) == {"unavailable"}
        rejected(compare(genuine, genuine, cut), ["archive"], "provenance unavailable")
    # A known digest from the wrong run cannot earn an exemption.
    original, identity = genuine[0], genuine[1][ENV]
    for k, v in (("mode", "compilation"), ("case", "ws_explicit"), ("precision", "32"),
                 ("turns", "4"), ("route", "attached"), ("n", "1025")):
        stale = dict(identity, config=dict(identity["config"], **{k: v}))
        pair = original, {ENV: stale}
        rejected(compare(pair, pair), ["old", "new"], "provenance unavailable")
    stale = dict(identity, config=dict(identity["config"], repeats="2"))
    try:
        compare(genuine, (original, {ENV: stale}))
    except ValueError as e:
        assert "expected 2 repeat controls" in str(e)
    else:
        raise AssertionError("missing final control accepted")
    # A second, unrelated rank cannot identify a rank-zero record.
    cut = record, {ENV: env, "environment_rank1.toml": dict(genuine[1][ENV], rank=1)}
    rejected(compare(cut, cut), ["old", "new"], "missing control artifacts")
    # The same data without either environment cannot earn a legacy exemption.
    old = genuine[0], {}
    rejected(compare(old, old), ["old", "new"], "provenance unavailable")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("run with Python assertions enabled")
    early()
    unknown(legacy())
    api.self_controls()
    print("OCT-MIGRATION-FORMAT verified")
