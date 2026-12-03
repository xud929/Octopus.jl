#!/usr/bin/env python3
"""Compare frozen API-preservation records without loading either Julia source.

Usage: python3 validation/api_migration_compare.py OLD NEW [--report-only]
                                       [--allow-configuration-differences]
Every TOML holding `final_hashes` is a record; each is compared in three parts.
physics: the initial and final coordinate bytes of every beam, the physical
  state, turns, losses, artifact observables and kick-scale receipts, and the
  compiled-operation projection `<record>_compiled.txt` byte for byte (missing
  on one side is a difference; absent on both is recorded as absent).
configuration: EVERY execution receipt, consumer, backend and values, as a
  multiset per consumer (receipts recorded from worker tasks may interleave),
  after the volatile fields declared in VOLATILE_RECEIPT_FIELDS below.
provenance: both roots as absolute paths, each root's environment_rank*.toml
  identity (driver, manifest, Julia, source, process threads, request), the
  SHA-256 of every file compared, and this tool's own SHA-256.
Exit status is nonzero on a physics or compiled difference, a missing or extra
record and, by default, any configuration difference. The option
--allow-configuration-differences is for deliberate cross-thread comparisons,
whose worker counts differ by construction: configuration differences are
still reported in full and the relaxation is recorded; physics is never
relaxed. --report-only records differences (e.g. unchanged CUDA atomic
controls) and exits 0; it does not turn a difference into a preservation pass
(`status` stays `different`). Preparation and warm timings remain raw evidence,
summarized separately; the stage-7 performance comparison follows the owner
ruling of 2026-12-01 (docs/design/api_reference_and_task_interfaces.md, last
section).
"""
import argparse
import collections
import hashlib
import json
import math
import os
from pathlib import Path
import statistics
import struct
import sys
import tomllib

# Receipt fields that differ between two runs of one configuration on one tree
# for reasons that are neither physics nor consumed configuration. Derived
# 2026-12-01 from an inventory of every consumer and key in the six archived
# numerical arms (docs/history/audit_api_migration_stage0_2026_12_01_evidence/
# comparisons_2026_12_01/receipt_key_inventory.txt). A field not listed here
# is compared exactly. "basename" keeps the file name and drops the directory;
# "drop" removes the field.
_OUT_DIRECTORY = ("absolute path under the run's out= directory, which differs "
                  "between arms by construction; the file name (the record label) "
                  "is still compared")
_DATAFLOW = ("set by message arrival timing in the dataflow schedule "
             "(src/tasks/strongstrong/pic_cpu_sliced.jl); the batched schedule "
             "the fixtures run records a constant 0")
VOLATILE_RECEIPT_FIELDS = {
    ("run_artifact_output", "artifact"): ("basename", _OUT_DIRECTORY),
    ("tracking_output", "artifact"): ("basename", _OUT_DIRECTORY),
    ("strong_strong_output", "artifact"): ("basename", _OUT_DIRECTORY),
    ("pic_slice_exchange", "wait_ns"): ("drop", "nanoseconds spent waiting, a clock; " + _DATAFLOW),
    ("pic_slice_exchange", "wait_calls"): ("drop", "number of blocking waits, " + _DATAFLOW),
    ("pic_slice_exchange", "scans"): ("drop", "number of progress-loop scans, " + _DATAFLOW),
}
# The artifact's outputs blocks that are not physics: the execution ledger
# (wall-clock `elapsed`) and the machine design snapshot. The ledger's
# continuation is still visible to the configuration part through the
# `run_artifact_output` receipt's `append`, `continued` and `execution`.
# `beam_references` (API migration stage 6, ruling 41): the per-execute! provenance of the design, initial,
# current and construction references -- bookkeeping of what the run was given and where the executor left
# the beam's reference, never a physics observable (the coordinates, losses and observables are compared).
NON_PHYSICS_OUTPUTS = ("execution", "machine", "beam_references")
IDENTITY_KEYS = ("driver_sha256", "manifest_sha256", "julia", "source", "project", "threads",
                 "rank", "ranks", "cuda", "device", "placement", "config")


def sha256(data):
    return None if data is None else hashlib.sha256(data).hexdigest()


def same(a, b):
    if type(a) is not type(b):
        return False
    if isinstance(a, float) and math.isnan(a) and math.isnan(b):
        return True
    if isinstance(a, dict):
        return a.keys() == b.keys() and all(same(a[k], b[k]) for k in a)
    if isinstance(a, list):
        return len(a) == len(b) and all(same(x, y) for x, y in zip(a, b))
    return a == b


def canonical_receipt(consumer, backend, values):
    """One receipt as a sortable string, after the declared volatile fields."""
    kept = dict(values)
    for (name, field), (treatment, _) in VOLATILE_RECEIPT_FIELDS.items():
        if name == consumer and field in kept:
            if treatment == "drop":
                del kept[field]
            else:
                kept[field] = os.path.basename(str(kept[field]))
    return json.dumps({"backend": backend, "values": kept}, sort_keys=True)


def records(root):
    result = {}
    for path in Path(root).glob("*.toml"):
        value = tomllib.loads(path.read_text())
        if "final_hashes" in value:
            result[path.name] = (path, value)
    return result


def arrays(path, precision):
    data = path.read_bytes()
    cursor = 0
    result = []
    code, width = ("f", 4) if precision == "Float32" else ("d", 8)
    while cursor < len(data):
        n = struct.unpack_from("<q", data, cursor)[0]
        cursor += 8
        result.append(struct.unpack_from(f"<{n}{code}", data, cursor))
        cursor += n * width
    assert cursor == len(data) and len(result) == 6
    return result


def physical(value):
    result = {key: value[key] for key in ("case", "precision", "output", "turns", "next_turn", "initial_state", "final_state", "losses")}
    outputs = value.get("outputs")
    if isinstance(outputs, dict):
        result["outputs"] = {k: v for k, v in outputs.items() if k not in NON_PHYSICS_OUTPUTS}
    result["scales"] = [r["values"] for r in value["receipts"] if r["consumer"] in ("strong_beam_scale", "strong_strong_collision")]
    return result


def difference(left, right):
    maximum = 0.0
    for a, b in zip(left, right):
        assert len(a) == len(b)
        for x, y in zip(a, b):
            if x == y or (math.isnan(x) and math.isnan(y)):
                continue
            if not math.isfinite(x) or not math.isfinite(y):
                return math.inf
            maximum = max(maximum, abs(x - y))
    return maximum


def receipts_by_consumer(value):
    result = collections.defaultdict(collections.Counter)
    for r in value.get("receipts", []):
        result[r["consumer"]][canonical_receipt(r["consumer"], r.get("backend"), r["values"])] += 1
    return result


def configuration(a, b, limit=6):
    """Every receipt of the two records; one row per consumer whose multiset differs."""
    left, right = receipts_by_consumer(a), receipts_by_consumer(b)
    rows = []
    for consumer in sorted(set(left) | set(right)):
        x, y = left.get(consumer, collections.Counter()), right.get(consumer, collections.Counter())
        if x == y:
            continue
        only_old, only_new = x - y, y - x
        rows.append({"consumer": consumer, "old_receipts": sum(x.values()), "new_receipts": sum(y.values()),
                     "only_in_old": sum(only_old.values()), "only_in_new": sum(only_new.values()),
                     "examples_only_in_old": [{"count": n, **json.loads(k)} for k, n in sorted(only_old.items())[:limit]],
                     "examples_only_in_new": [{"count": n, **json.loads(k)} for k, n in sorted(only_new.items())[:limit]]})
    compared = sum(sum(c.values()) for c in left.values()), sum(sum(c.values()) for c in right.values())
    return {"equal": not rows, "receipts_compared": {"old": compared[0], "new": compared[1]},
            "consumers_compared": len(set(left) | set(right)), "differences": rows}


def compiled(old, new, stem):
    """The compiled-operation projection, byte for byte."""
    paths = Path(old) / f"{stem}_compiled.txt", Path(new) / f"{stem}_compiled.txt"
    a, b = (p.read_bytes() if p.is_file() else None for p in paths)
    row = {"old_sha256": sha256(a), "new_sha256": sha256(b)}
    if a is None and b is None:
        return {**row, "status": "absent_on_both", "equal": True}
    if a is None or b is None:
        return {**row, "status": "missing_on_one_side", "equal": False,
                "missing_in": "old" if a is None else "new"}
    if a == b:
        return {**row, "status": "exact", "equal": True}
    offset = next((i for i, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
    return {**row, "status": "different", "equal": False, "old_bytes": len(a), "new_bytes": len(b),
            "first_differing_byte": offset}


def environments(root):
    """Each root's identity, from every environment_rank*.toml it holds."""
    rows = []
    for path in sorted(Path(root).glob("environment_rank*.toml")):
        data = path.read_bytes()
        value = tomllib.loads(data.decode())
        rows.append({"file": path.name, "sha256": sha256(data), **{k: value.get(k) for k in IDENTITY_KEYS}})
    return rows


def compare(old, new):
    before, after = records(old), records(new)
    missing, extra = sorted(before.keys() - after.keys()), sorted(after.keys() - before.keys())
    rows = []
    for name in sorted(before.keys() & after.keys()):
        a_path, a = before[name]
        b_path, b = after[name]
        files = {name: {"old": sha256(a_path.read_bytes()), "new": sha256(b_path.read_bytes())}}
        coordinates = []
        if len(a["final_hashes"]) != len(b["final_hashes"]):
            coordinates.append({"stage": "all", "exact": False,
                                "beams": [len(a["final_hashes"]), len(b["final_hashes"])]})
        else:
            for stage in ("initial", "final"):
                for index in range(len(a["final_hashes"])):
                    filename = f"{a_path.stem}_{stage}_{index + 1}.bin"
                    left, right = Path(old) / filename, Path(new) / filename
                    ah, bh = sha256(left.read_bytes()), sha256(right.read_bytes())
                    # Verify each record refers to the actual bytes, then compare.
                    assert ah == a[f"{stage}_hashes"][index], (str(left), "bytes differ from the record's hash")
                    assert bh == b[f"{stage}_hashes"][index], (str(right), "bytes differ from the record's hash")
                    files[filename] = {"old": ah, "new": bh}
                    coordinates.append({"stage": stage, "beam": index + 1, "exact": ah == bh,
                        "max_abs_difference": difference(arrays(left, a["precision"]), arrays(right, b["precision"]))})
        before_physics, after_physics = physical(a), physical(b)
        physics_equal = same(before_physics, after_physics)
        projection = compiled(old, new, a_path.stem)
        if projection["status"] != "absent_on_both":
            files[f"{a_path.stem}_compiled.txt"] = {"old": projection["old_sha256"], "new": projection["new_sha256"]}
        receipts = configuration(a, b)
        physics_exact = physics_equal and projection["equal"] and all(r["exact"] for r in coordinates)
        rows.append({"case": name, "files": files, "coordinates": coordinates,
                     "physical_and_observable_values_equal": physics_equal,
                     "physics_differences": sorted(k for k in before_physics.keys() | after_physics.keys()
                                                   if not same(before_physics.get(k), after_physics.get(k))),
                     "compiled": projection, "configuration": receipts,
                     "physics_exact": physics_exact, "exact": physics_exact and receipts["equal"]})
    physics_exact = bool(before) and not missing and not extra and all(r["physics_exact"] for r in rows)
    configuration_exact = all(r["configuration"]["equal"] for r in rows)
    return {"status": "exact" if physics_exact and configuration_exact else "different",
            "physics_status": "exact" if physics_exact else "different",
            "configuration_status": "exact" if configuration_exact else "different",
            "missing": missing, "extra": extra, "empty": not before, "records_compared": len(rows),
            "compiled_absent_on_both": sum(r["compiled"]["status"] == "absent_on_both" for r in rows),
            "cases": rows}


def timings(root):
    result = {}
    for path in Path(root).glob("performance_*.toml"):
        value = tomllib.loads(path.read_text())
        rows = value["rows"]
        seconds = [r["seconds"] / value["turns"] for r in rows]
        result[path.name] = {"repeats": len(rows), "seconds_per_turn": seconds,
            "median_seconds_per_turn": statistics.median(seconds),
            "min_seconds_per_turn": min(seconds), "max_seconds_per_turn": max(seconds),
            "bytes_per_turn": [r["bytes"] / value["turns"] for r in rows],
            "cache_bytes": [r["cache_bytes"] for r in rows],
            "all_warm_digests_equal": all(r["digests"] == rows[0]["digests"] for r in rows),
            "construction": value["construction"], "compile_and_bind": value["compile_and_bind"],
            "first_execution_after_bind": value["first_execution_after_bind"]}
    return result


def self_controls():
    """Each comparison this tool makes must be able to fail; checked on every run."""
    assert not same({"turn": 3}, {"turn": 4})
    assert not same({"luminosity": [1.0]}, {"luminosity": [math.nextafter(1.0, 2.0)]})
    assert difference([(1.0,)], [(math.nextafter(1.0, 2.0),)]) > 0.0
    def workers(n):
        return {"receipts": [{"consumer": "cpu_logical_workers", "backend": "CPUThreadsBackend",
                              "values": {"workers": n, "pool_threads": 4}}]}
    assert configuration(workers(4), workers(4))["equal"]
    assert not configuration(workers(4), workers(2))["equal"]
    assert not configuration(workers(4), {"receipts": workers(4)["receipts"] * 2})["equal"]
    def artifact(path):
        return canonical_receipt("run_artifact_output", "CPUThreadsBackend", {"artifact": path, "continued": False})
    assert artifact("/a/x.h5") == artifact("/b/x.h5") and artifact("/a/x.h5") != artifact("/a/y.h5")
    def exchange(ns, messages):
        return canonical_receipt("pic_slice_exchange", "CPUThreadsBackend", {"wait_ns": ns, "messages": messages})
    assert exchange(1, 2) == exchange(5, 2) and exchange(1, 2) != exchange(1, 3)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("old")
    parser.add_argument("new")
    parser.add_argument("--report-only", action="store_true")
    parser.add_argument("--allow-configuration-differences", action="store_true")
    args = parser.parse_args()
    self_controls()
    tool = Path(__file__).resolve()
    report = compare(args.old, args.new)
    report["provenance"] = {
        "tool": {"path": str(tool), "sha256": sha256(tool.read_bytes())},
        "old": {"root": str(Path(args.old).resolve()), "environments": environments(args.old)},
        "new": {"root": str(Path(args.new).resolve()), "environments": environments(args.new)},
        "volatile_receipt_fields": [{"consumer": c, "field": f, "treatment": t, "reason": r}
                                    for (c, f), (t, r) in sorted(VOLATILE_RECEIPT_FIELDS.items())],
        "non_physics_outputs": list(NON_PHYSICS_OUTPUTS)}
    report["old_timings"] = timings(args.old)
    report["new_timings"] = timings(args.new)
    report["report_only"] = args.report_only
    report["configuration_differences_allowed"] = args.allow_configuration_differences
    if args.allow_configuration_differences:
        report["relaxation"] = ("--allow-configuration-differences: configuration differences are reported, "
                                "not failed (a deliberate cross-thread comparison); physics is not relaxed")
    failed = report["physics_status"] != "exact" or (
        report["configuration_status"] != "exact" and not args.allow_configuration_differences)
    report["exit_code"] = 0 if args.report_only or not failed else 1
    for side in ("old", "new"):
        if not report["provenance"][side]["environments"]:
            print(f"api_migration_compare: the {side} root holds no environment_rank*.toml, "
                  "so its provenance is unrecorded", file=sys.stderr)
    print(json.dumps(report, indent=2, sort_keys=True))
    return report["exit_code"]


if __name__ == "__main__":
    raise SystemExit(main())
