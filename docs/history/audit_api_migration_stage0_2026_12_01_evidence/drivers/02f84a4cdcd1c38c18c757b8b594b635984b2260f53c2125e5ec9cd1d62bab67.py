#!/usr/bin/env python3
"""Calibrate timing resolution on two unchanged process arms, then compare.

calibrate CONTROL_A CONTROL_B OUTPUT_JSON
compare CALIBRATION OLD_A OLD_B NEW_A NEW_B OUTPUT_JSON
self-test

Every arm has at least 21 restored warm samples and 21 fresh preparation
samples, after the first JIT-inclusive observation. The unchanged A/B arms
define each metric's resolution: the larger absolute endpoint of the central
99% empirical bootstrap interval of log(median(B)/median(A)), using 10,000
resamples and a fixed seed. This is a measured timing resolution, never a
physics tolerance. A new/old comparison is resolved as non-regressing only
when its 99% upper endpoint is inside that pre-established resolution band
and its lower endpoint does not resolve a positive slowdown. A clear positive
shift always remains unresolved, however broad the historical controls were.
An unresolved result requires investigation/additional balanced process arms;
overlapping observed ranges alone do not pass it. Raw samples and initial
JIT/allocations remain in the Julia records, including failed comparisons.

Run final OLD/NEW processes in balanced ABBA order with identical placement
and consumed settings. This script cannot certify the machine was quiet or
explain a shifted median; the campaign record and independent review do so.
"""
import json
import math
from pathlib import Path
import random
import statistics
import subprocess
import sys
import tempfile
import tomllib

REPEATS = 10000
SEED = 20261201
METRICS = ("warm", "construction", "compile_and_bind", "first_execution_after_bind")


def load(root):
    found = {}
    environment = tomllib.loads((Path(root) / "environment_rank0.toml").read_text())
    for path in Path(root).glob("performance_*.toml"):
        data = tomllib.loads(path.read_text())
        data["environment"] = environment
        assert len(data["rows"]) >= 21 and len(data["fresh_rows"]) >= 21, path
        values = {"warm": [r["seconds"] / data["turns"] for r in data["rows"]]}
        for metric in METRICS[1:]:
            values[metric] = [r["measurement"][metric]["seconds"] for r in data["fresh_rows"]]
        found[path.name] = (data, values)
    assert found, f"no timing records in {root}"
    return found


def interval(a, b, seed=SEED):
    assert a and b and min(a) > 0 and min(b) > 0
    rng = random.Random(seed)
    ratios = sorted(math.log(statistics.median(rng.choices(b, k=len(b))) /
                             statistics.median(rng.choices(a, k=len(a)))) for _ in range(REPEATS))
    return ratios[int(0.005 * REPEATS)], ratios[int(0.995 * REPEATS)]


def matching(arms):
    keys = arms[0].keys()
    assert all(arm.keys() == keys for arm in arms), "timed fixture sets differ"
    for key in keys:
        for field in ("case", "precision", "n", "turns"):
            assert all(arm[key][0][field] == arms[0][key][0][field] for arm in arms), (key, field)
        for field in ("threads", "rank", "ranks"):
            assert all(arm[key][0]["environment"][field] == arms[0][key][0]["environment"][field] for arm in arms), (key, field)
        for field in ("backend", "threads", "shard", "ranks", "placement", "warmup_seconds", "sample_windows"):
            assert all(arm[key][0]["environment"]["config"].get(field) == arms[0][key][0]["environment"]["config"].get(field) for arm in arms), (key, field)
    return sorted(keys)


def signature(record):
    environment=record["environment"]
    return {"fixture": {k:record[k] for k in ("case","precision","n","turns")},
            "runtime": {k:environment.get(k) for k in ("threads","blas_threads","fftw_threads","rank","ranks","placement")},
            "requested": {k:environment["config"].get(k) for k in ("backend","threads","shard","ranks","placement","warmup_seconds","sample_windows")}}


def calibrate(a_root, b_root):
    a, b = load(a_root), load(b_root)
    results = {}
    for case in matching([a, b]):
        results[case] = {}
        for metric in METRICS:
            x, y = a[case][1][metric], b[case][1][metric]
            low, high = interval(x, y)
            results[case][metric] = {"control_median_ratio": statistics.median(y) / statistics.median(x),
                "log_interval": [low, high], "log_resolution": max(abs(low), abs(high)),
                "samples": [len(x), len(y)]}
    return {"bootstrap_resamples": REPEATS, "seed": SEED, "control_arms": [a_root, b_root],
            "settings": {case:signature(a[case][0]) for case in results}, "metrics": results}


def compare(calibration, old_a, old_b, new_a, new_b):
    arms = [load(root) for root in (old_a, old_b, new_a, new_b)]
    results = {}
    for case in matching(arms):
        assert calibration["settings"][case] == signature(arms[0][case][0]), (case,"calibration settings differ")
        results[case] = {}
        for metric in METRICS:
            old = arms[0][case][1][metric] + arms[1][case][1][metric]
            new = arms[2][case][1][metric] + arms[3][case][1][metric]
            low, high = interval(old, new)
            resolution = calibration["metrics"][case][metric]["log_resolution"]
            results[case][metric] = {"median_ratio": statistics.median(new) / statistics.median(old),
                "ratio_interval": [math.exp(low), math.exp(high)], "control_resolution_ratio": math.exp(resolution),
                "resolved_positive_shift": low > 0.0,
                "status": "within_control_resolution" if high <= resolution and low <= 0.0 else "unresolved"}
    return {"metrics": results, "status": "within_control_resolution" if
        all(v["status"] == "within_control_resolution" for row in results.values() for v in row.values()) else "unresolved"}


def main(args):
    if args == ["self-test"]:
        assert interval([1.0] * 21, [1.0] * 21) == (0.0, 0.0)
        low, high = interval([1.0] * 21, [1.2] * 21)
        assert low > 0.0 and high > 0.0
        # Exercise the command-line verdict and exit code, not merely the
        # interval helper: an accidentally unconditional pass must fail here.
        with tempfile.TemporaryDirectory(prefix="api_timing_control_") as tmp:
            root = Path(tmp)
            for label, value in (("old_a", 1.0), ("old_b", 1.0), ("new_a", 1.2), ("new_b", 1.2),
                                 ("wide_b", 1.3), ("other_a", 1.0), ("other_b", 1.0)):
                arm = root / label
                arm.mkdir()
                (arm / "environment_rank0.toml").write_text('threads=4\nrank=0\nranks=1\n[config]\nbackend="cpu"\nthreads="4"\nshard="chunk_aligned"\nranks="2"\n')
                text = 'case="control"\nprecision="Float64"\nn=1\nturns=1\n'
                text += ''.join(f'[[rows]]\nseconds={value}\n' for _ in range(21))
                for _ in range(21):
                    text += '[[fresh_rows]]\n'
                    for metric in METRICS[1:]:
                        text += f'[fresh_rows.measurement.{metric}]\nseconds={value}\n'
                (arm / "performance_control.toml").write_text(text)
                if label.startswith("other"):
                    env=arm / "environment_rank0.toml"
                    env.write_text(env.read_text().replace('threads=4','threads=1').replace('threads="4"','threads="1"'))
            command = [sys.executable, __file__]
            calibration = root / "calibration.json"
            subprocess.run(command + ["calibrate", str(root / "old_a"), str(root / "old_b"), str(calibration)], check=True, capture_output=True)
            for labels, expected in ((("old_a", "old_b"), 0), (("new_a", "new_b"), 1)):
                output = root / f"comparison_{expected}.json"
                result = subprocess.run(command + ["compare", str(calibration), str(root / "old_a"), str(root / "old_b"),
                    str(root / labels[0]), str(root / labels[1]), str(output)], capture_output=True)
                assert result.returncode == expected, result.stderr
                assert json.loads(output.read_text())["status"] == ("unresolved" if expected else "within_control_resolution")
            broad=root / "broad.json"
            subprocess.run(command + ["calibrate",str(root / "old_a"),str(root / "wide_b"),str(broad)],check=True,capture_output=True)
            result=subprocess.run(command + ["compare",str(broad),str(root / "old_a"),str(root / "old_b"),
                str(root / "new_a"),str(root / "new_b"),str(root / "broad_comparison.json")],capture_output=True)
            assert result.returncode==1, "broad historical noise certified a clear 20 percent slowdown"
            wrong=root / "wrong_settings.json"
            subprocess.run(command + ["calibrate",str(root / "other_a"),str(root / "other_b"),str(wrong)],check=True,capture_output=True)
            result=subprocess.run(command + ["compare",str(wrong),str(root / "old_a"),str(root / "old_b"),
                str(root / "old_a"),str(root / "old_b"),str(root / "wrong_comparison.json")],capture_output=True)
            assert result.returncode!=0, "calibration from a different consumed thread setting was accepted"
        print("TIMING-CONTROLS CLI identity exits 0; injected 20 percent slowdown exits 1")
        return 0
    if len(args) == 4 and args[0] == "calibrate":
        report = calibrate(args[1], args[2])
    elif len(args) == 7 and args[0] == "compare":
        report = compare(json.loads(Path(args[1]).read_text()), *args[2:6])
    else:
        raise SystemExit(__doc__)
    Path(args[-1]).write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
    print(report.get("status", "calibration recorded"))
    return 1 if report.get("status") == "unresolved" else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
