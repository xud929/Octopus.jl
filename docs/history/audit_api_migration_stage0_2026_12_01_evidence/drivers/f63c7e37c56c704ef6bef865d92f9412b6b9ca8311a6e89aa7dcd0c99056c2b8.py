#!/usr/bin/env python3
"""Compare frozen API-preservation records without loading either Julia source.

Usage: python3 validation/api_migration_compare.py OLD NEW [--report-only]
The default exits nonzero on a changed coordinate or physical/artifact value,
or missing case. --report-only records differences (e.g. unchanged CUDA atomic
controls); it does not turn a difference into a preservation pass. Preparation
and warm timings remain raw evidence and are summarized separately. Final
performance acceptance additionally requires interleaved old/new process arms
at fixed placement and an explanation for any shifted median.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import statistics
import struct
import tomllib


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
        # Execution timestamps, file/source provenance and design snapshots may
        # change; particle observables, loss attribution, random offsets may not.
        result["outputs"] = {k: v for k, v in outputs.items() if k not in ("execution", "machine")}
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


def compare(old, new):
    before, after = records(old), records(new)
    if not before or before.keys() != after.keys():
        return {"status": "different", "missing": sorted(before.keys() - after.keys()), "extra": sorted(after.keys() - before.keys()), "empty": not before}
    rows = []
    for name in sorted(before):
        a_path, a = before[name]
        b_path, b = after[name]
        coordinates = []
        for stage in ("initial", "final"):
            for index in range(len(a["final_hashes"])):
                filename = f"{a_path.stem}_{stage}_{index + 1}.bin"
                left, right = Path(old) / filename, Path(new) / filename
                ah, bh = hashlib.sha256(left.read_bytes()).hexdigest(), hashlib.sha256(right.read_bytes()).hexdigest()
                # Verify each record refers to the actual bytes, then compare.
                assert ah == a[f"{stage}_hashes"][index]
                assert bh == b[f"{stage}_hashes"][index]
                coordinates.append({"stage": stage, "beam": index + 1, "exact": ah == bh,
                    "max_abs_difference": difference(arrays(left, a["precision"]), arrays(right, b["precision"]))})
        physics_equal = same(physical(a), physical(b))
        rows.append({"case": name, "coordinates": coordinates, "physical_and_observable_values_equal": physics_equal,
                     "exact": physics_equal and all(r["exact"] for r in coordinates)})
    return {"status": "exact" if all(r["exact"] for r in rows) else "different", "cases": rows}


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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("old")
    parser.add_argument("new")
    parser.add_argument("--report-only", action="store_true")
    args = parser.parse_args()
    # Independent defect controls for numeric and structured observations.
    assert not same({"turn": 3}, {"turn": 4})
    assert not same({"luminosity": [1.0]}, {"luminosity": [math.nextafter(1.0, 2.0)]})
    assert difference([(1.0,)], [(math.nextafter(1.0, 2.0),)]) > 0.0
    report = compare(args.old, args.new)
    report["old_timings"] = timings(args.old)
    report["new_timings"] = timings(args.new)
    report["report_only"] = args.report_only
    print(json.dumps(report, indent=2, sort_keys=True))
    return 0 if report["status"] == "exact" or args.report_only else 1


if __name__ == "__main__":
    raise SystemExit(main())
