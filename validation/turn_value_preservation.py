#!/usr/bin/env python3
"""Capture turn values for comparison against the stage 0 baseline. Python 3.11+, Julia, CPU and CUDA.

    python3 validation/turn_value_preservation.py run result/tv-new
    python3 validation/turn_value_preservation.py collect result/tv-new
    python3 validation/turn_value_preservation.py check result/tv-new

run launches each Julia instrument twice in fresh processes and collects it.
collect re-reads both sets of files, checks the actual configuration, verifies
the recorded coordinate hashes and emits summary/*.tsv plus a SHA-256 manifest.
check re-collects and compares deterministic keys to the committed reference.
Same-backend, same-precision bitwise comparison only. CUDA records with atomic
variation in the API instrument retain both observed hashes and their internal
repeat distances. They are observations, never bitwise passes. Compare their
raw archives with turn_value_distances.py when judging a migration.
"""
import argparse
import hashlib
import math
import re
import struct
import subprocess
import sys
import tomllib
from pathlib import Path

sys.dont_write_bytecode = True
import api_migration_compare as api

ROOT = Path(__file__).resolve().parents[1]
REFERENCE = ROOT / "validation/reference/turn_values_stage0"
BACKENDS = {"cpu": "CPUThreadsBackend", "cuda": "CUDABackend"}
PASSES = ("baseline", "repeat")
TYPES = {"Float32": "f", "Float64": "d"}
INSTRUMENTS = {
    "api": ("api_migration_preservation.jl", dict(precision="both", mode="numerics",
            case="all", n="1025", turns="3", repeats="7")),
    "ramp": ("api_migration_ramp_preservation.jl", dict(precision="both", n="257", turns="6")),
    "fixtures": ("turn_value_fixtures.jl", {}),
}


def require(condition, problem):
    if not condition:
        raise ValueError(problem)


def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def settings(instrument, backend):
    args = dict(INSTRUMENTS[instrument][1], backend=backend)
    if instrument == "api" and backend == "cpu":
        args["threads"] = "4"
    return args


def run(root):
    root.mkdir(parents=True, exist_ok=False)
    for name in PASSES:
        for backend in BACKENDS:
            dest = root / name / backend
            dest.mkdir(parents=True)
            for instrument, (driver, _) in INSTRUMENTS.items():
                cmd = ["julia", "--startup-file=no", "--project=.", "--threads=4",
                       f"validation/{driver}", f"out={dest / instrument}"]
                cmd.extend(f"{k}={v}" for k, v in settings(instrument, backend).items())
                log = dest / f"{instrument}.log"
                print("Running", *cmd, "log", log, flush=True)
                with log.open("x") as stream:
                    subprocess.run(cmd, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT, check=True)


def environment(folder, backend):
    instrument = folder.name
    filename = "environment_rank0.toml" if instrument == "api" else "environment.toml"
    env = tomllib.loads((folder / filename).read_text())
    config = env["config" if instrument == "api" else "settings"]
    require(settings(instrument, backend).items() <= config.items(), f"{folder}: wrong settings")
    require(env["driver_sha256"] == sha(ROOT / "validation" / INSTRUMENTS[instrument][0]),
            f"{folder}: wrong instrument")
    if backend == "cuda":
        require(env["cuda"] and env["device"] != "inactive", f"{folder}: CUDA inactive")
    else:
        require(env["device"] == "inactive", f"{folder}: unexpected device")
    return env


def read_pairs(path):
    pairs = {}
    for line in path.read_text().splitlines():
        key, value = line.split("\t")
        require(key and value and key not in pairs, f"{path}: invalid or duplicate key {key}")
        pairs[key] = value
    require(pairs, f"{path}: empty")
    return pairs


def fixtures(folder, backend):
    pairs = read_pairs(folder / "fixtures.tsv")
    coordinates = {k.removesuffix(".coordinates_sha256") for k in pairs if k.endswith(".coordinates_sha256")}
    crab = {key for key in coordinates if key.startswith("crab.")}
    expected = crab | {f"rf.{t}" for t in TYPES}
    if backend == "cpu":
        expected.update(("strong.beam1", "strong.beam2"))
        require(int(pairs["strong.passes"]) > 0, folder)
    require(len(crab) == 4 and coordinates == expected, f"{folder}: incomplete fixtures")
    artifacts = list(folder.rglob("*.h5"))
    require(len(artifacts) == len(crab) + len(TYPES) and all(p.stat().st_size for p in artifacts), folder)
    for key in coordinates:
        source = key.split(".beam")[0]
        strong = source == "strong"
        n = 64 if strong else 10000 if key in crab else 129
        precision = key.split(".")[1] if key.startswith("rf.") else "Float64"
        require(pairs[source + ".backend"] == BACKENDS[backend] and
                pairs[source + ".rng_method"] == "philox" and pairs[source + ".first_turn"] == "0" and
                int(pairs[source + ".turns"]) == (3 if strong else 128), key)
        if not strong:
            prefix = "crab_noise_" + key.split(".")[1] + "_" if key in crab else key + "."
            require(sum(p.name.startswith(prefix) for p in artifacts) == 1, f"{folder}: missing {key} HDF5")
        if backend == "cpu":
            require(pairs[source + ".pool_threads"] == "4", key)
        path = folder / (key + ".bin")
        require(pairs[key + ".type"] == precision and int(pairs[key + ".particles"]) == n and
                path.stat().st_size == 6 * n * struct.calcsize(TYPES[precision]) and
                pairs[key + ".coordinates_sha256"] == sha(path), path)
    return pairs


def ramp(folder, backend):
    environment(folder, backend)
    require(not any(folder.glob("*_refusal.toml")), f"{folder}: refused ramp")
    turns = int(settings("ramp", backend)["turns"])
    results = {}
    endpoints = {}
    for path in sorted(folder.glob("*_split*.toml")):
        data = tomllib.loads(path.read_text())
        dtype = TYPES[data["precision"]]
        key = f'{data["case"]}_{data["precision"]}_flat{str(data["flat"]).lower()}'
        stem = key + "_split" + str(data["split"]).lower()
        require(stem == path.stem, path)
        rows = data["rows"]
        expected = list(range(1, turns + 1)) if data["split"] else [turns]
        require([row["next_turn"] for row in rows] == expected, f"{path}: window")
        receipts = data["receipts"]
        windows = [r for r in receipts if r["consumer"] == "turn_values" and "reference_program = (name =" in r["values"]]
        require(len(windows) == len(rows) and all(r["backend"] == BACKENDS[backend] for r in windows),
                f"{path}: ramp receipts")
        initial = {"coordinates": data["initial"], "digest": data["initial_digest"], "next_turn": 0}
        start = 0
        for row, receipt in zip(rows, windows):
            end = row["next_turn"]
            step = 0 if data["flat"] else 1e5
            require(f"first_turn = {start}, turns = {end - start}," in receipt["values"] and
                    row["entrance_E0"] == 2.5e9 + start * step and
                    row["exit_E0"] == 2.5e9 + end * step, f"{path}: reference window {start}")
            start = end
        for row in [initial, *rows]:
            coords = row["coordinates"]
            n = int(settings("ramp", backend)["n"])
            require(len(coords) == 6 and all(len(x) == n for x in coords), f"{path}: coordinates")
            digest = hashlib.sha256()
            for x in coords:
                require(all(map(math.isfinite, x)), f"{path}: nonfinite coordinate")
                digest.update(struct.pack(f"<{n}{dtype}", *x))
            require(row["digest"] == digest.hexdigest(), f"{path}: turn {row['next_turn']} digest")
            fields = {k: v for k, v in row.items() if k != "coordinates"}
            results[f"{stem}.{row['next_turn']}"] = " ".join(f"{k}={fields[k]}" for k in sorted(fields))
        endpoints.setdefault(key, set()).add((initial["digest"], rows[-1]["digest"]))
    # Five instrument scenarios x two precisions x constant/changing x whole/split.
    require(len(endpoints) == 5 * len(TYPES) * 2 and len(results) == len(endpoints) * (turns + 3),
            f"{folder}: incomplete ramp roster")
    require(all(len(v) == 1 for v in endpoints.values()), f"{folder}: split windows differ")
    return results


def api_record(path, data, backend, config):
    case, precision = data["case"], data["precision"]
    mode = "artifact" if data["output"] else "bare"
    require(path.stem == f"{case}_{precision}_{mode}_rank0", path)
    turns = int(config["turns"])
    beams = 1 if case.startswith("ws_") else 2
    require(data["turns"] == data["next_turn"] == turns, path)

    # Even a CUDA run can record a host-side collective. Check each requested
    # policy at the consumers that actually implement it.
    def receipts(consumer):
        found = [r for r in data["receipts"] if r["consumer"] == consumer]
        require(all(r["backend"] == BACKENDS[backend] for r in found), f"{path}: {consumer}")
        return [r["values"] for r in found]

    if backend == "cuda":
        launches = receipts("cuda_fused_launch")
        require(launches and all(v["threads"] == 128 for v in launches), f"{path}: launch policy")
    else:
        workers = receipts("cpu_logical_workers")
        policy = data["policy_control"]
        require(any(v["workers"] == 4 for v in workers) and all(v["pool_threads"] == 4 for v in workers) and
                policy["status"] == "consumed" and policy["requested"] == 4 and
                policy["counterfactual"] == 3, f"{path}: worker policy")
    explicit = case.endswith("_explicit")
    if beams == 1:
        scales = receipts("strong_beam_scale")
        form = "explicit" if explicit else "physics"
        require(scales and all(s["elements"][0]["form"] == form for s in scales), path)
    else:
        solvers = receipts("solver_runtime")
        require(solvers and all(s["solver"] == case.removesuffix("_explicit") and
                (s["configuration"]["kbb1"] != "nothing") == explicit for s in solvers), path)
    for stage in ("initial", "final"):
        hashes, states = data[stage + "_hashes"], data[stage + "_state"]
        require(len(hashes) == len(states) == beams, path)
        for i, (digest, state) in enumerate(zip(hashes, states)):
            binary = path.with_name(f"{path.stem}_{stage}_{i+1}.bin")
            n = int(config["n"]) + i * 128
            require(state["coordinate_type"] == precision and state["local_n"] == state["global_n"] == n
                    and sha(binary) == digest and all(len(x) == n for x in api.arrays(binary, precision)),
                    binary)

    controls = data["controls"]
    api.control_floor(data)
    require(len(controls) == int(config["repeats"]), path)
    for index, c in enumerate(controls, 1):
        require(c["repeat"] == index and c["split"] == bool(index % 2) and c["next_turn"] == turns
                and c["initial_digests"] == data["initial_hashes"], f"{path}: control {index} input or window")
        require(len(c["digests"]) == len(c["differences"]) == beams, path)
        for d, digest, final in zip(c["differences"], c["digests"], data["final_hashes"]):
            require(math.isfinite(d) and d >= 0 and (d == 0) == (digest == final),
                    f"{path}: control {index} distance and digest disagree")

    windows = receipts("turn_values")
    require([w["beam"] for w in windows] == list(range(1, beams + 1)), f"{path}: beam order")
    for i, window in enumerate(windows, 1):
        require(window["first_turn"] == window["lookahead"] == 0 and
                window["turns"] == window["fills"] == turns and window["sources"] == 2,
                f"{path}: beam {i} window")
        require(window["active"] is True and window["requested_turn_value_buffer"] ==
                window["turn_value_buffer"] == 0 and window["rows"] == 1 and
                window["row_bytes"] == window["bytes"] > 0 and window["budget"] == 64 * 1024**2,
                f"{path}: beam {i} buffer")
        require(len(window["source_metadata"]) == len(window["placements"]) == 2, f"{path}: beam {i}")
        require([p["field"] for p in window["placements"]] == ["phase[1]", "phase"], path)
        for j, s in enumerate(window["source_metadata"]):
            require(s["name"] == ("crab", "rf")[j] and s["kind"] == "white" and s["lanes"] == [1]
                    and s["sigma"] == struct.unpack(TYPES[precision], struct.pack(TYPES[precision], 1e-4))[0]
                    and s["rng_id"] == (82000, 83000)[j]+i and s["outputs"] == 1 and s["seed"] == 123456789
                    and s["method"] == "philox", f"{path}: beam {i} source {j}")
    artifacts = receipts("run_artifact_output")
    require(len(artifacts) == int(data["output"]), f"{path}: artifact receipt")
    if not data["output"]:
        require(all(item["outputs"] == "nothing" for item in [data, *controls]), path)
        return
    require(artifacts[0]["recording"] and artifacts[0]["record_turn_values"] and
            not artifacts[0]["append"] and path.with_suffix(".h5").stat().st_size, path)
    # Check complete observable series before an exact match can hide a broken control.
    api.output_floors(data)
    # With append=false only the last window of a split control is on disk.
    # Compare each retained suffix and reconstruct every phase independently.
    full = {}
    for item in [data, *controls]:
        out = item["outputs"]
        start = int(item.get("split", False))
        ledger = out["execution"]
        require(ledger["start_turn"] == [start] and ledger["turns"] == [turns-start] and
                ledger["current_turn"] == [turns-1] and ledger["rng_method"] == ["philox"] and
                ledger["rng_seed"] == [123456789], f"{path}: execution ledger")
        group, = out["turn_values"]
        require(group["first_turn"] == start and group["turns"] == group["rows"] == turns - start
                and group["recording"] and len(group["sources"]) == 2 * beams and
                len(group["placements"]) == 2 * beams, f"{path}: recording")
        for j, (src, field, values, phases) in enumerate(zip(
                group["sources"], group["placements"], group["values"], group["fields"], strict=True)):
            receipt = windows[j // 2]
            other = receipt["source_metadata"][j % 2]
            reported = receipt["placements"][j % 2]
            require(all(field[k] == v for k,v in reported.items() if k != "source_ids")
                    and field["source_ids"] == [src["id"]] and reported["source_ids"] == [other["id"]]
                    and src["beam"] == field["beam"] == j // 2 + 1 and
                    all(src[k] == v for k,v in other.items() if k != "id"), f"{path}: source {j}")
            require(len(values) == turns-start and all(map(math.isfinite, values)), f"{path}: series {j}")
            base = (0.1, 0.02)[j % 2]
            require(phases == [base + v for v in values], f"{path}: phase {j}")
            raw = struct.pack(f"<{len(values)}d", *values)
            require(raw == full.setdefault(j, raw)[8*start:], f"{path}: control series {j}")


def api_records(folder, backend):
    env = environment(folder, backend)
    require(env["threads"] == 4 and env["ranks"] == 1 and env["rank"] == 0 and
            env["manifest_sha256"] == sha(ROOT / "Manifest.toml"), folder)
    records = api.records(folder)
    cases = {"ws_derived", "ws_explicit"}
    cases.update(s + suffix for s in env["solvers"] for suffix in ("", "_explicit"))
    roster = {f"{case}_{t}_{mode}_rank0.toml" for case in cases for t in TYPES for mode in ("bare", "artifact")}
    require(records.keys() == roster, f"{folder}: API roster differs at {sorted(records.keys() ^ roster)}")
    for name, (path, data) in records.items():
        require(path.name == name, path)
        api_record(path, data, backend, env["config"])
    return records


def equal(a, b, label):
    changed = [k for k in sorted(a.keys() | b.keys()) if a.get(k) != b.get(k)]
    require(not changed, f"{label}: {len(changed)} changed, missing or extra keys, first {changed[:4]}")


def collect(root, check):
    exact = {}
    observations = ["backend\trecord\tbaseline_final_sha256\trepeat_final_sha256\tbaseline_max_abs\trepeat_max_abs\tbetween_max_abs"]
    for backend in BACKENDS:
        dirs = [root / p / backend for p in PASSES]
        for directory in dirs:
            for driver, marker in (("api", f"API-PRESERVATION COMPLETE backend={backend} rank=0"),
                                   ("ramp", "API-RAMP-PRESERVATION COMPLETE"),
                                   ("fixtures", "TURN-VALUE FIXTURES COMPLETE all ")):
                log = directory / f"{driver}.log"
                require(log.read_text().count(marker) == 1, f"{log}: missing or duplicate completion")
        for reader in (fixtures, ramp):
            first, second = [reader(d / reader.__name__, backend) for d in dirs]
            equal(first, second, f"{backend} {reader.__name__} repeat")
            exact.update({f"{backend}.{reader.__name__}.{key}": v for key, v in first.items()})
            print(backend, reader.__name__, len(first), "keys identical")
        old, new = [d / "api" for d in dirs]
        a, b = [api_records(d, backend) for d in (old, new)]
        for directory in dirs:
            for instrument in ("api", "ramp"):
                env = environment(directory / instrument, backend)
                for field in ("device", "julia"):
                    key = f"{backend}.environment.{field}"
                    require(exact.setdefault(key, env[field]) == env[field], f"{directory}: {field} changed")
        equal(dict.fromkeys(a), dict.fromkeys(b), f"{backend} API roster")
        variable = 0
        for name in sorted(a):
            left, right = a[name][1], b[name][1]
            key = f"{backend}.api.{name}"
            require(left["initial_hashes"] == right["initial_hashes"], f"{key}: initial state")
            exact[key + ".initial"] = ",".join(left["initial_hashes"])
            if left["output"]:
                def series(record):
                    return [struct.pack(f"<{len(values)}d", *values)
                            for values in record["outputs"]["turn_values"][0]["values"]]
                require(series(left) == series(right), f"{key}: modulation series")
                exact[key + ".series"] = ",".join(hashlib.sha256(x).hexdigest() for x in series(left))
            finals = [",".join(r["final_hashes"]) for r in (left, right)]
            floors = [api.control_floor(r) for r in (left, right)]
            between = max(api.difference(*(api.arrays(d / f"{Path(name).stem}_final_{i+1}.bin", left["precision"])
                                           for d in (old, new))) for i in range(len(left["final_hashes"])))
            observations.append("\t".join(map(str, (backend, name, *finals, *floors, between))))
            if max(floors) > 0:
                require(backend == "cuda" and not left["case"].startswith(("ws_", "GaussianPoissonSolver")),
                        f"{key}: unexpected repeat variation")
                variable += 1
            else:
                require(finals[0] == finals[1], f"{key}: different endpoints with zero control floor")
                exact[key + ".final"] = finals[0]
        print(backend, len(a), "API records,", variable, "with measured repeat variation")
    offsets = [{k.removeprefix(b): v for k, v in exact.items()
                if k.startswith(b + ".") and k.endswith((".series_sha256", ".series", ".strengths"))}
               for b in BACKENDS]
    require(sum(k.endswith(".series_sha256") for k in offsets[0]) == 34, "expected 32 crab and two RF series")
    equal(*offsets, "CPU/CUDA offset series and RF strengths")
    if check:
        reference = read_pairs(REFERENCE / "exact.tsv")
        require(reference.keys() == exact.keys(), f"reference keys differ at {sorted(reference.keys() ^ exact.keys())}")
        changes = ["category\tkey\told\tnew"]
        for key in sorted(reference):
            old, new = reference[key], exact[key]
            if old == new:
                continue
            if re.search(r"\.ramp\.(weak_derived_Float(32|64)_flatfalse|two_noise_Float32_flat(true|false))_", key):
                category = "7a" if "weak_derived" in key else "D8"
                require(int(key.rsplit(".",1)[1]) >= (2 if category == "7a" else 1), f"{key}: initial state")
                without_digest = lambda v: re.sub(r"\bdigest=[0-9a-f]{64}\b", "", v)
                require(without_digest(old) == without_digest(new), f"{key}: change outside the digest")
            elif re.search(r"\.fixtures\.rf\.Float(32|64)\.(coordinates_sha256|strengths)$", key) or \
                    key.endswith(".fixtures.rf.Float32.strength_noise.series_sha256") or \
                    re.search(r"\.api\..*_Float32_.*\.toml\.(series|final)$", key):
                category = "D8"
            elif key == "cpu.fixtures.strong.passes":
                require(int(new) >= int(old), "strong-strong fixture lost assertions")
                category = "test_count"
            else:
                raise ValueError(f"unapproved reference change in {key}: {old} vs {new}")
            changes.append(f"{category}\t{key}\t{old}\t{new}")
        print("Changed reference entries (see summary/changes.tsv):", len(changes)-1)
    summary = root / "summary"
    summary.mkdir(exist_ok=True)
    if check:
        (summary / "changes.tsv").write_text("\n".join(changes) + "\n")
    (summary / "exact.tsv").write_text("".join(f"{k}\t{exact[k]}\n" for k in sorted(exact)))
    (summary / "api.tsv").write_text("\n".join(observations) + "\n")
    files = [p for name in PASSES for p in sorted((root / name).rglob("*")) if p.is_file()]
    (summary / "SHA256SUMS").write_text("".join(f"{sha(p)}  {p.relative_to(root)}\n" for p in files))
    print("Verified", len(exact), "repeatable keys.", "Reference checked with 7a and D8 reported separately." if check else "Capture only.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("run", "collect", "check"))
    parser.add_argument("root", type=Path)
    args = parser.parse_args()
    root = args.root.resolve()
    if args.action == "run":
        run(root)
    collect(root, args.action == "check")
