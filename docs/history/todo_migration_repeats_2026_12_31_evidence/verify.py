"""Run python3 -B docs/history/todo_migration_repeats_2026_12_31_evidence/verify.py from the project root.

Exercise compare() on the tracked migration records. Substitute matching
coordinate bytes in memory to isolate the observations. Use live.py for
the independent on-disk test with Julia's actual particle bytes.
"""
from copy import deepcopy
import json
import math
from pathlib import Path
import struct
import sys
import tarfile
import tomllib
from unittest.mock import patch

sys.path.insert(0, str(Path.cwd() / "validation"))
import api_migration_compare as api

HISTORY = Path("docs/history")
DATA = HISTORY / "deploy_migration_2026_12_30_evidence"
NAME = "ws_derived_Float64_artifact_rank0.toml"
RUNS = json.loads((DATA / "records.json").read_text())
BASE = RUNS["live"]["records"][NAME]
EARLY = RUNS["d03cafae"]["records"][NAME]


def compare(left, right, declarations=(), device=False):
    # Only the record loader and raw bytes are substituted. The comparison,
    # declaration reader's consumers and device verdict run unmodified.
    raw = struct.pack("<qd", 1, 0.) * 6
    digest = [api.sha256(raw)]

    def records(root):
        r = deepcopy(left if root == "old" else right)
        r["initial_hashes"] = r["final_hashes"] = digest
        for c in r["controls"]:
            c["initial_digests"] = c["digests"] = digest
        return {NAME: (Path(NAME), r)}

    with patch.object(api, "records", records), patch.object(Path, "read_bytes", return_value=raw):
        return api.compare("old", "new", declarations, device="old" if device else None)


def expect(result, status, key=None):
    row, = result["cases"]
    assert result["status"] == status, (status, result["status"], row["physics_differences"])
    assert result["configuration_status"] == "exact"
    assert row["physics_accepted"] is (status != "different")
    if key:
        assert row["physics_differences"] == [key] and not row["physics_exact"]
    return row


def moment(window):
    return window["outputs"]["moments"]["beam1"]["m100000"]


def controls():
    clean = expect(compare(BASE, BASE), "exact")
    edited = deepcopy(BASE)
    moment(edited)[0] = math.nextafter(moment(edited)[0], math.inf)
    expect(compare(BASE, edited), "different", "outputs")
    for i, turns in enumerate(([1, 2], [0, 1, 2])):
        for series in (moment, lambda w: w["outputs"]["luminosity"]["ip"]["value"]):
            edited = deepcopy(BASE)
            window = edited["controls"][i]
            assert window["outputs"]["luminosity"]["ip"]["turn"] == turns
            xs = series(window)
            xs[0] = math.nextafter(xs[0], math.inf)
            assert xs[0] != series(BASE["controls"][i])[0]
            for device in (False, True):
                expect(compare(BASE, edited, device=device), "different", "control_outputs")
        clock = deepcopy(BASE)
        clock["controls"][i]["outputs"]["execution"]["elapsed"][0] += 1
        expect(compare(BASE, clock), "exact")

    assert clean["control_output_counts"] == {"old": 2, "new": 2}
    for change in (lambda cs: cs[0].update(repeat=7), lambda cs: cs[0].update(split=False),
                   lambda cs: cs.reverse(), lambda cs: cs.pop(), lambda cs: cs[0].pop("outputs")):
        edited = deepcopy(BASE)
        change(edited["controls"])
        expect(compare(BASE, edited), "different")
    partial = deepcopy(BASE)
    del partial["controls"][0]["outputs"]
    for message in ("control 1: missing or unexpected artifact", "missing control artifacts"):
        error = expect(compare(partial, partial), "different")["invalid_artifacts"]
        assert error == {"old": message, "new": message}
        partial["controls"][1].pop("outputs", None)


def legacy():
    archive = (HISTORY / "audit_api_migration_stage0_2026_12_01_evidence" /
               "corrections_2026_12_01" / "green_runs_records.tar.gz")
    with tarfile.open(archive) as stream:
        rows = [tomllib.loads(stream.extractfile(n).read().decode())
                for n in stream.getnames() if n.endswith("_artifact_rank0.toml")]
    assert len(rows) == 24 and sum(len(r["controls"]) for r in rows) == 26
    for r in rows:
        assert all("outputs" not in c for c in r["controls"])
        assert api.output_floors(r) is None and api.control_floor(r) == 0.
    old = next(r for r in rows if r["case"] == "ws_derived" and r["precision"] == "Float64")
    row = expect(compare(old, old), "exact")
    assert row["control_output_counts"] == {"old": 0, "new": 0}
    changed = deepcopy(old)
    moment(changed)[0] = math.nextafter(moment(changed)[0], math.inf)
    expect(compare(old, changed), "different", "outputs")
    missing = deepcopy(EARLY)
    for c in missing["controls"]:
        del c["outputs"]
    # The early turn_modulation schema alone cannot date a record.
    assert expect(compare(missing, missing), "exact")["control_output_counts"] == {"old": 0, "new": 0}
    for a, b in ((missing, EARLY), (EARLY, missing)):
        expect(compare(a, b), "different", "control_outputs")
    bare = RUNS["live"]["records"][NAME.replace("artifact", "bare")]
    nonroot = dict(bare, output=True, receipts=[dict(consumer="run_artifact_output", values={"execution": "nothing"})])
    for record in (bare, nonroot):
        assert expect(compare(record, record), "exact")["control_output_counts"] == {"old": None, "new": None}
    lost = dict(nonroot, receipts=[dict(consumer="run_artifact_output", values={"execution": 1})])
    assert expect(compare(lost, lost), "different")["invalid_artifacts"]["old"] == "missing run artifact"


def declarations():
    rule = dict(id="mod", kind="output_key", records=[NAME], key="turn_modulation",
                old="present", new="absent", source="probe", reason="remove one group")
    edited = deepcopy(EARLY)
    for w in [edited, *edited["controls"]]:
        del w["outputs"][rule["key"]]
    expect(compare(EARLY, edited, [rule]), "exact_after_declarations")
    for i in (0, 1):
        other = deepcopy(edited)
        moment(other["controls"][i])[0] += 1.
        expect(compare(EARLY, other, [rule]), "different", "control_outputs")
        other["controls"][i] = EARLY["controls"][i]
        result = compare(EARLY, other, [rule])
        assert result["declarations_unmet"] == 1
        expect(result, "different")
    try:
        compare(EARLY, edited, [rule, dict(rule, id="again")])
    except ValueError as exc:
        assert "multiple declarations" in str(exc)
    else:
        raise AssertionError("duplicate output_key accepted")


def floors():
    # Manufacture a nonzero endpoint floor. At absolute turn 1, the
    # whole control alone can supply a floor of one Float64 step.
    for i in (0, 1):
        for steps in range(4):
            edited = deepcopy(BASE)
            edited["controls"][0]["differences"][0] = 1e-10
            for w in [edited, *edited["controls"]]:
                j = 1 - int(w.get("split", False))
                for _ in range(steps + int(w is edited["controls"][i])):
                    moment(w)[j] = math.nextafter(moment(w)[j], math.inf)
            result = compare(BASE, edited, device=True)
            rule = result["cases"][0]["device_rule"]
            assert rule["F_r"] == 1e-10 and rule["factor"] == 2.
            assert rule["class"] == "non_deterministic"
            assert rule["accepted"] is (steps <= 2 * i), (i, steps, rule)
            if i:
                leaf, = rule["outputs"]
                assert leaf["floor_new"] == math.ulp(moment(BASE)[1]) and leaf["ratio"] == steps


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("run with Python assertions enabled")
    controls()
    legacy()
    declarations()
    floors()
    api.self_controls()
    print("OCT-MIGRATION-REPEATS verified")
