"""Compare a turn-value capture with verified stage-0 or stage-2 archives (Python 3.11+).

    python3 -B validation/turn_value_distances.py BASELINE CURRENT REPORT

First run turn_value_preservation.py check on CURRENT. No references are
updated. The numerical comparison keeps the original factor of two on CUDA
control distances and equality on CPU. Even differences expected from D8 are
printed as differences. The exit code is 1 if any API numerical comparison
fails, including a same-tree control. Inputs must have the original layout.
"""

import argparse
import csv
import hashlib
import math
from pathlib import Path
import re
import struct
import tomllib

import api_migration_compare as api
import turn_value_preservation as tv
from turn_value_preservation import require


def coordinates(path, precision):
    code = tv.TYPES[precision]
    raw = path.read_bytes()
    n = len(raw) // (6 * struct.calcsize(code))
    data = struct.unpack(f"<{n*6}{code}", raw)
    return [data[j * n : (j + 1) * n] for j in range(6)]


def distances(xs, ys):
    for x, y in zip(xs, ys, strict=True):
        yield api.series_difference(x, y)


def fixtures(old, new, backend, report):
    a, b = (tv.read_pairs(p / "fixtures.tsv") for p in (old, new))
    for path in sorted(old.glob("*.bin")):
        if path.name.endswith(".draws.bin"):
            # A post-D8 capture keeps two vectors, old and new. The
            # second is the actual recorded vector for this archive.
            continue
        key = path.stem
        precision = a[key + ".type"]
        left, right = (coordinates(p / path.name, precision) for p in (old, new))
        diff = list(distances(left, right))
        exact = a[key + ".coordinates_sha256"] == b[key + ".coordinates_sha256"]
        require(exact or key.startswith("rf."), f"{backend} {key}: unexplained coordinate change")
        report.writerow((backend, key, "coordinates", exact, max(diff), "", *diff))
        if not key.startswith("rf."):
            continue
        x, y = ([float(v) for v in rec[key + ".strengths"].split(",")] for rec in (a, b))
        code = tv.TYPES[precision]

        # Julia prints shortest round-trippable Float32. Read through that
        # type before subtracting. Python's float alone would be a wider value.
        def typed(values):
            fmt = f"<{len(values)}{code}"
            return struct.unpack(fmt, struct.pack(fmt, *values))

        x, y = typed(x), typed(y)
        require(len(x) == len(y) == 128, key)
        report.writerow(
            (
                backend,
                key,
                "strength",
                x == y,
                api.series_difference(x, y),
                sum(u != v for u, v in zip(x, y, strict=True)),
                *([""] * 6),
            )
        )
        raw = (new / (key + ".draws.bin")).read_bytes()
        n = len(x)
        prior = old / (key + ".draws.bin")
        if prior.is_file():
            require(len(raw) == prior.stat().st_size == 16*n, key)
            raw = prior.read_bytes()[8*n:] + raw[8*n:]
        draws = struct.unpack(f"<{2*n}d", raw)
        for i, rec in enumerate((a, b)):
            require(
                hashlib.sha256(raw[8 * n * i : 8 * n * (i + 1)]).hexdigest()
                == rec[key + ".strength_noise.series_sha256"],
                f"{backend} {key}: draw replay differs from actual series",
            )
        report.writerow(
            (
                backend,
                key,
                "draw",
                draws[:n] == draws[n:],
                api.series_difference(draws[:n], draws[n:]),
                sum(u != v for u, v in zip(draws[:n], draws[n:], strict=True)),
                *([""] * 6),
            )
        )


def ramps(old, new, backend, report):
    for path in sorted(old.glob("*_split*.toml")):
        a, b = (tomllib.loads((root / path.name).read_text()) for root in (old, new))
        require(a["initial_digest"] == b["initial_digest"], f"{path}: starting state")
        for x, y in zip(a["rows"], b["rows"], strict=True):
            require(all(x[k] == y[k] for k in x if k not in ("coordinates", "digest")), f"{path}: controls")
            if x["digest"] != y["digest"]:
                why = "7a" if a["case"] == "weak_derived" else "D8"
                require(
                    (why == "7a" and not a["flat"] and x["next_turn"] >= 2)
                    or (a["case"] == "two_noise" and a["precision"] == "Float32"),
                    f"{path}: change",
                )
                report.writerow(
                    (backend, path.name, x["next_turn"], why, *distances(x["coordinates"], y["coordinates"]))
                )


def wrapper_projection(text):
    """Keep both nominal cavity copies, remove just the old draw container
    and the new equivalent mutable binding. Draws are compared separately.
    """
    typename = r"Thin(?:Crab|RF)Cavity\{[^{}]*\}"
    old = r"Octopus\.(?:Crab|RF)CavityNoise\{(?:[^{}]|\{(?:[^{}]|\{[^{}]*\})*\})*\}, Nothing"
    new = r"Octopus\._TurnCell\{" + typename + r"\}"
    text = re.sub(
        r"TurnModulated\{(" + typename + r"), (?:" + old + "|" + new + r")\}", r"TurnModulated{\1}", text
    )
    # Both fields are literal tuples emitted by runtime_snapshot. Each
    # match is a single balanced tuple, even with a nested local reference.
    item = r"[^()]"
    for _ in range(10):
        item = r"(?:[^()]|\(" + item + r"*\))"
    for key, prefix in (("rule", r"Octopus\.(?:Crab|RF)CavityNoise"), ("dependence", r"Octopus\._TurnCell")):
        pattern = rf', :{key} => \((?=type = "{prefix}\{{){item}*\)'
        if key == "rule":
            pattern += ", :dependence => nothing"
        text = re.sub(pattern, "", text)
    return text


def noise(data):
    """Return the phase noise by beam, placement and lane on either tree."""
    old = [r["values"] for r in data["receipts"] if r["consumer"] == "turn_modulation"]
    if old:
        (window,) = old
        keys = [
            (e["beam"], e["element"], e["slots"][0]["rng_id"], e["slots"][0]["sigma"]) for e in window["elements"]
        ]
        values = (
            [e["slots"][0]["series"] for e in data["outputs"]["turn_modulation"][0]["elements"]]
            if data["output"]
            else []
        )
    else:
        windows = [r["values"] for r in data["receipts"] if r["consumer"] == "turn_values"]
        names = {"crab": "ThinCrabCavity", "rf": "ThinRFCavity"}
        keys = [
            (s["beam"], names[s["name"]], s["rng_id"], s["sigma"]) for w in windows for s in w["source_metadata"]
        ]
        values = data["outputs"]["turn_values"][0]["values"] if data["output"] else []
    return keys, values


def compare_api(old, new, arm, backend, cases, failures, draws):
    """The original control rule on every common output and endpoint.
    Changing products are checked independently above and by the collector.
    """
    gpu = backend == "cuda"
    old_records, new_records = api.records(old), api.records(new)
    require(len(old_records) == 40 and old_records.keys() == new_records.keys(), "API roster")
    passed = 0
    for name in sorted(old_records):
        (pa, a), (pb, b) = old_records[name], new_records[name]
        migrated = any(r["consumer"] == "turn_modulation" for r in a["receipts"]) and any(
            r["consumer"] == "turn_values" for r in b["receipts"]
        )
        excluded = ("turn_modulation", "turn_values") if migrated else ()
        ka, va = noise(a)
        kb, vb = noise(b)
        require(ka == kb and len(va) == len(vb) == (len(ka) if a["output"] else 0), f"{name}: mapped noise keys")
        for key, x, y in zip(ka, va, vb, strict=True) if va else ():
            d = api.series_difference(x, y)
            require(
                math.isfinite(d) and (not d or (migrated and a["precision"] == "Float32")), f"{name}: changed draw"
            )
            draws.writerow((arm, backend, name, *key, d))
        projection = [path.with_name(path.stem + "_compiled.txt").read_text() for path in (pa, pb)]
        compiled = projection[0] == projection[1] or (
            migrated and wrapper_projection(projection[0]) == wrapper_projection(projection[1])
        )

        def compatible(data):
            rows = []
            for receipt in data["receipts"]:
                if receipt["consumer"] in excluded:
                    continue
                r = dict(receipt)
                vals = dict(r["values"])
                if r["consumer"] == "turn_values" and "turn_value_buffer" in vals:
                    # The unbuffered fixture keeps the original receipt.
                    # Check every added field before comparing the rest.
                    expected = dict(active=True, requested_turn_value_buffer=0,
                                    turn_value_buffer=0, rows=1, row_bytes=vals["bytes"],
                                    budget=64 * 1024**2)
                    for k, v in expected.items():
                        require(api.same(vals.pop(k), v), f"{name}: unexpected {k}")
                if migrated and r["consumer"] == "run_artifact_output" and "record_turn_modulation" in vals:
                    vals["record_turn_values"] = vals.pop("record_turn_modulation")
                rows.append({**r, "values": vals})
            return {"receipts": rows}

        diff = api.configuration(compatible(a), compatible(b))["differences"]
        configuration = ",".join(d["consumer"] for d in diff)
        coordinates = []
        require(
            len(a["initial_hashes"])
            == len(b["initial_hashes"])
            == len(a["final_hashes"])
            == len(b["final_hashes"]),
            f"{name}: beam count",
        )
        for stage in ("initial", "final"):
            for i in range(1, len(a["initial_hashes"]) + 1):
                paths = [p.with_name(f"{p.stem}_{stage}_{i}.bin") for p in (pa, pb)]
                hashes = [tv.sha(p) for p in paths]
                require(hashes == [v[stage + "_hashes"][i - 1] for v in (a, b)], f"{name}: coordinate file")
                require(stage != "initial" or hashes[0] == hashes[1], f"{name}: starting state")
                delta = api.difference(*(api.arrays(p, a["precision"]) for p in paths))
                coordinates.append(dict(stage=stage, exact=hashes[0] == hashes[1], max_abs_difference=delta))
        physics = [api.physical(record, excluded_outputs=excluded) for record in (a, b)]
        exact = api.same(*physics) and all(c["exact"] for c in coordinates)
        rule = api.device_judgement(a, b, a, coordinates, *physics, 2.0, excluded) if gpu else {}
        endpoint = max(c["max_abs_difference"] for c in coordinates if c["stage"] == "final")
        bound = 2.0 * rule.get("F_r", 0)
        accepted = rule.get("accepted", exact) and compiled and not configuration
        cases.writerow((arm, backend, name, endpoint, bound, compiled, configuration or "equal", exact, accepted))
        passed += accepted
        if accepted:
            continue
        if not compiled:
            failures.writerow((arm, backend, name, "compiled_projection", "different", 0, 0, 0))
        if configuration:
            failures.writerow((arm, backend, name, "configuration", configuration, 0, 0, 0))
        if endpoint > bound:
            failures.writerow(
                (arm, backend, name, "coordinates", endpoint, api.control_floor(a), api.control_floor(b), bound)
            )
        for k in physics[0]:
            if k != "outputs" and not api.same(physics[0][k], physics[1][k]):
                failures.writerow((arm, backend, name, k, "different", 0, 0, 0))
        left, right = (api.leaves(api.physics_outputs(v, excluded)) for v in (a, b))
        require(left.keys() == right.keys(), f"{name}: changed output coverage")
        f1, f2 = (api.output_floors(v, excluded) for v in (a, b))
        for k in sorted(left):
            d = api.series_difference(left[k], right[k])
            limit = 2 * max(f1[k], f2[k]) if bound else 0.0
            if d > limit:
                failures.writerow((arm, backend, name, k, d, f1[k], f2[k], limit))
    print(arm, backend, passed, "of 40 accepted")
    return passed == 40


def main(old, new, dest):
    dest.mkdir(parents=True, exist_ok=True)
    good = True
    with (dest / "cases.tsv").open("w") as c, (dest / "exceptions.tsv").open("w") as e, (dest / "ramp.tsv").open(
        "w"
    ) as r, (dest / "fixtures.tsv").open("w") as f, (dest / "draws.tsv").open("w") as d:
        cases, failures, ramp, fixture, draws = (
            csv.writer(s, delimiter="\t", lineterminator="\n") for s in (c, e, r, f, d)
        )
        cases.writerow(
            "arm backend record endpoint_max_abs bound compiled_projected configuration exact accepted".split()
        )
        failures.writerow("arm backend record output max_abs first_floor second_floor bound".split())
        ramp.writerow("backend record next_turn change x px y py z pz".split())
        fixture.writerow("backend record quantity exact max_abs changed_count x px y py z pz".split())
        draws.writerow("arm backend record beam element rng_id sigma max_abs".split())
        for backend in tv.BACKENDS:
            baseline = old / "baseline" / backend
            migrated = new / "baseline" / backend
            fixtures(baseline / "fixtures", migrated / "fixtures", backend, fixture)
            ramps(baseline / "ramp", migrated / "ramp", backend, ramp)
            for arm, source, target in (
                ("control", baseline, old / "repeat" / backend),
                ("baseline", baseline, migrated),
                ("repeat", baseline, new / "repeat" / backend),
                ("same_tree", migrated, new / "repeat" / backend),
            ):
                good &= compare_api(source / "api", target / "api", arm, backend, cases, failures, draws)
    return 0 if good else 1


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("baseline", "current", "report"):
        parser.add_argument(key, type=Path)
    args = parser.parse_args()
    raise SystemExit(main(args.baseline, args.current, args.report))
