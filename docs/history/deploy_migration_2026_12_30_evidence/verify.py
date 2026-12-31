"""Replay 68.6 from the captured records, optionally checking a fresh CPU run.

Python 3.11+. Run python3 -B verify.py [NEW_LIVE_RUN]. No device is used.
Compare the isolated step-9 edit exactly, reject the later lock and current
records, and measure current differences against the tracked stage-0 archive.
"""
from copy import deepcopy
import json
import math
from pathlib import Path
import sys
import tarfile
import tomllib

from capture import HERE, ROOT, DRIVER, EXPLICIT, NAMES, REVISIONS, SOURCES, api, capture, digest, require

ARCHIVE = (HERE.parent / "audit_api_migration_stage0_2026_12_01_evidence" /
           "corrections_2026_12_01" / "green_runs_records.tar.gz")
ART = "ws_derived_Float64_artifact_rank0.toml"


def refuses(label, fn, *args):
    try:
        fn(*args)
    except ValueError as exc:
        return str(exc)
    raise ValueError("unexpected acceptance: " + label)


def check_run(run, expected, explicit=False):
    case, precision, names = ("ws_explicit", "64", EXPLICIT) if explicit else ("ws_derived", "both", NAMES)
    env, rows, raw = (run[k] for k in ("environment", "records", "raw"))
    require(set(rows) == names and set(run["sources"]) == set(SOURCES), "coverage")
    require(env["threads"] == env["placement"]["default_threads"] == 4
            and env["device"] == "inactive" and (env["rank"], env["ranks"]) == (0, 1)
            and env["driver_sha256"] == run["sources"][DRIVER]
            and env["manifest_sha256"] == run["sources"]["Manifest.toml"], "run environment")
    for key, value in dict(backend="cpu", mode="numerics", case=case, threads="4",
                           n="257", precision=precision, turns="3", repeats="2", route="explicit").items():
        require(env["config"][key] == value, key)
    for name, row in rows.items():
        stem = Path(name).stem
        require(row["turns"] == row["next_turn"] == 3 and row["case"] == case
                and row["precision"] in name and row["output"] is ("_artifact_" in name)
                and api.beam_count(row) == 1 and len(row["controls"]) == 2
                and api.control_floor(row) == 0, name)
        for stage in ("initial", "final"):
            require(row[stage + "_hashes"] == [raw[f"{stem}_{stage}_1.bin"]]
                    and row[stage + "_state"][0]["local_n"] == 257, name)
        scales = [r["values"] for r in row["receipts"] if r["consumer"] == "strong_beam_scale"]
        form = "explicit" if explicit else "physics"
        require(scales and all(s["elements"][0]["form"] == form for s in scales), name + " scale")
        workers = [r["values"] for r in row["receipts"] if r["consumer"] == "cpu_logical_workers"]
        require(any(w["workers"] == 4 for w in workers) and all(w["pool_threads"] == 4 for w in workers),
                name + " workers")
        policy = row["policy_control"]
        require(policy["requested"] == 4 and policy["counterfactual"] == 3
                and policy["status"] == "consumed" and policy["moved"] == [{"workers": 4, "receipts": 3}]
                and policy["final_digests"] == row["final_hashes"] and policy["next_turn"] == 3, name)
        for c in row["controls"]:
            require(c["initial_digests"] == row["initial_hashes"] and c["digests"] == row["final_hashes"], name)
        if not row["output"]:
            require(all(x["outputs"] == "nothing" for x in [row, *row["controls"]]), name)
            continue
        api.step9_record(row, name, expected)
        bare = rows[name.replace("_artifact_", "_bare_")]
        for stage in ("initial", "final"):
            require(row[stage + "_hashes"] == bare[stage + "_hashes"], name)
        # Independent of the cross-tree comparison, compare the three
        # absolute turn schedules, including every retained split row.
        for i, item in enumerate([row, *row["controls"]]):
            start = int(i == 1)
            out = item["outputs"]
            ledger = out["execution"]
            for k, v in dict(start_turn=start, turns=3-start, current_turn=2,
                             rng_seed=123456789, rng_method="philox").items():
                require(ledger[k] == [v], k)
            for group, label in (("luminosity", expected["channel"]), ("moments", "beam1")):
                columns = out[group][label]
                primary = row["outputs"][group][label]
                for k, v in primary.items():
                    require(api.same(columns[k], v[start:] if isinstance(v, list) else v),
                            f"{name} window {i} {group}.{k}")


def exact(a, b, name):
    """Two ordinary records with the same spelling, including bare siblings."""
    require(api.configuration(a, b)["equal"], name + " receipts")
    require(api.same({k: v for k, v in a.items() if k != "receipts"},
                     {k: v for k, v in b.items() if k != "receipts"}), name)


def archived_comparison(before, after, live):
    require(digest(ARCHIVE) == "3189cc642d4d4567f5d5e1d752961f96ff342b01c0e80f9ac5dc181709fe95c2",
            "stage-0 archive changed")
    with tarfile.open(ARCHIVE) as archive:
        frozen = tomllib.loads(archive.extractfile("ws/" + ART).read().decode())
        env = tomllib.loads(archive.extractfile("ws/environment_rank0.toml").read().decode())
    require(env["config"]["threads"] == "4" and env["config"]["repeats"] == "1"
            and len(frozen["controls"]) == 1 and "outputs" not in frozen["controls"][0],
            "stage-0 control layout")
    old, new, today = (r["records"][ART] for r in (before, after, live))
    require("missing artifact" in refuses("original vs current", api.step9_pair, frozen, today, ART),
            "stage 0 must fail full comparison")
    for key in frozen.keys() - {"outputs", "receipts", "controls"}:
        require(api.same(frozen[key], old[key]), "stage 0 " + key)
    for key, value in frozen["controls"][0].items():
        require(api.same(value, old["controls"][0][key]), "frozen control " + key)
    for key in ("moments", "luminosity", "losses", "turn_modulation"):
        require(api.same(frozen["outputs"][key], old["outputs"][key]), "frozen " + key)
    # Check the declared edit independently, in the forward direction.
    old_out = frozen["outputs"]
    expected = dict(old_out["luminosity"]["strong_beam_1"], s=0.125)
    require(api.same(new["outputs"]["luminosity"], {"ip": expected})
            and api.same(today["outputs"]["luminosity"], {"ip": expected}), "frozen luminosity")
    probe = dict(old_out["moments"]["beam1"], path="ring1/beam1")
    require(api.same(new["outputs"]["moments"], {"beam1": probe}), "frozen moments")
    observed = today["outputs"]["moments"]["beam1"]
    gaps = {k: api.series_difference(probe[k], observed[k]) for k in api.MOMENT_KEYS if probe[k] != observed[k]}
    require(set(gaps) == {"m000100", "m000101", "m000110", "m010100", "m100100"}
            and max(gaps.values()) == 1.6940658945086007e-21, "unexpected live moment differences")
    require(frozen["initial_hashes"] == today["initial_hashes"] and frozen["final_hashes"] != today["final_hashes"],
            "stage-0 endpoint")
    return gaps


def explicit_comparison(before, after, live):
    """Neighbour with independent kick and luminosity scales, same observation sites."""
    for run, spelling in ((before, api.STEP9_OLD), (after, api.STEP9_NEW), (live, api.STEP9_NEW)):
        check_run(dict(run["explicit"], sources=run["sources"]), spelling, explicit=True)
    for name in sorted(EXPLICIT):
        a, b, d = (arm["explicit"]["records"][name] for arm in (before, after, live))
        compiled = Path(name).stem + "_compiled.txt"
        require(before["explicit"]["raw"][compiled] == after["explicit"]["raw"][compiled], name)
        if not a["output"]:
            exact(a, b, name)
            continue
        exact(*api.step9_pair(a, b, name), name)
        with tarfile.open(ARCHIVE) as archive:
            frozen = tomllib.loads(archive.extractfile("all_t4/" + name).read().decode())
        for key in ("initial_hashes", "final_hashes", "initial_state", "final_state", "losses"):
            require(api.same(frozen[key], a[key]), name + " " + key)
        for key in ("moments", "luminosity", "losses", "turn_modulation"):
            require(api.same(frozen["outputs"][key], a["outputs"][key]), name + " " + key)
        refuses("explicit current tree", api.step9_pair, a, d, name)


def mutations(old, new):
    """Change exactly one fact per copy. Include aliases, controls and unrelated fields."""
    errors = {}
    for i in range(3):
        def change(label, fn):
            b = deepcopy(new)
            out = [b, *b["controls"]][i]["outputs"]
            fn(out["luminosity"]["ip"], out["moments"]["beam1"])
            key = f"window {i} {label}"
            errors[key] = refuses(key, api.step9_pair, old, b, ART)

        def bump(series):
            series[0] = math.nextafter(series[0], math.inf)

        change("luminosity", lambda l, p: bump(l["value"]))
        change("unrelated moment", lambda l, p: bump(p["m100000"]))
        change("missing moment", lambda l, p: p.pop("m000200"))
        change("extra column", lambda l, p: p.update(extra=[1.0]))
        change("short series", lambda l, p: l["value"].pop())
        change("reordered turns", lambda l, p: l["turn"].reverse())
        change("wrong path", lambda l, p: p.update(path="ring2/beam1"))
        change("missing path", lambda l, p: p.pop("path"))
        change("existing s", lambda l, p: p.update(s=0.0))
        change("wrong s", lambda l, p: l.update(s=0.0))
        change("nonfinite", lambda l, p: p["m010000"].__setitem__(0, math.nan))

    for label, edit in (
        ("two labels", lambda b: b["outputs"]["luminosity"].update(strong_beam_1={})),
        ("extra probe", lambda b: b["outputs"]["moments"].update(beam2={})),
        ("wrong receipt", lambda b: next(r for r in b["receipts"] if r["consumer"] == "tracking_output")
         ["values"].update(channels=["strong_beam_1"])),
        ("missing repeat", lambda b: b["controls"].pop()),
        ("changed policy", lambda b: b["policy_control"].update(requested=2)),
        ("ledger", lambda b: b["outputs"]["execution"].update(rng_seed=[1])),
        ("reference", lambda b: b["outputs"]["beam_references"].update(unrelated=0)),
        ("other case", lambda b: b.update(case="GaussianPoissonSolver")),
    ):
        b = deepcopy(new)
        edit(b)
        errors[label] = refuses(label, api.step9_pair, old, b, ART)
    errors["reversed"] = refuses("reversed", api.step9_pair, new, old, ART)
    errors["unchanged"] = refuses("unchanged", api.step9_pair, old, old, ART)
    return errors


def check_delta(before, after, lock, live):
    for name in sorted(NAMES):
        a, b, c, d = (arm["records"][name] for arm in (before, after, lock, live))
        compiled = Path(name).stem + "_compiled.txt"
        require(before["raw"][compiled] == after["raw"][compiled] == lock["raw"][compiled],
                name + " compiled projection")
        require(a["initial_hashes"] == d["initial_hashes"] and a["final_hashes"] != d["final_hashes"],
                name + " live differences")
        if not a["output"]:
            exact(a, b, name)
            exact(a, c, name)
            continue
        require(not api.same(api.physical(a), api.physical(b)) and not api.configuration(a, b)["equal"],
                "raw differences must be visible")
        exact(*api.step9_pair(a, b, name), name)
        why = refuses("lock event", api.step9_pair, a, c, name)
        require(why == "undeclared changes in run_artifact_output", why)
        require("final_hashes" in refuses("current tree", api.step9_pair, a, d, name), name)
        # Prove the reason for the lock rejection by EXTRA insertion into
        # the earlier receipt. Never remove an exception from the comparator.
        patched = deepcopy(b)
        receipt, = [r for r in patched["receipts"] if r["consumer"] == "run_artifact_output"]
        require("lock_event" not in receipt["values"], "pre-lock receipt")
        receipt["values"]["lock_event"] = "nothing"
        exact(api.step9_record(patched, name, api.STEP9_NEW),
              api.step9_record(c, name, api.STEP9_NEW), name)
    gaps = archived_comparison(before, after, live)
    explicit_comparison(before, after, live)
    errors = mutations(before["records"][ART], after["records"][ART])
    return dict(stage0_to_current_moment_gaps=gaps, refused=errors)


def repeat(new, live):
    require(new["sources"] == live["sources"], "repeat source mismatch")
    check_run(new, api.STEP9_NEW)
    for name in NAMES:
        a, b = (r["records"][name] for r in (new, live))
        if a["output"]:
            a, b = (api.step9_record(row, name, api.STEP9_NEW) for row in (a, b))
        exact(a, b, name)
        text = Path(name).stem + "_compiled.txt"
        require(new["raw"][text] == live["raw"][text], name + " repeat compilation")


def main():
    if len(sys.argv) > 2:
        raise SystemExit(__doc__)
    api.self_controls()
    decl, = api.load_declarations(HERE / "declarations.json")
    require(decl["kind"] == "weak_strong_artifact"
            and {n for n in NAMES if api.applies(decl, n)} == {n for n in NAMES if "_artifact_" in n},
            "declaration scope")
    hashes = json.loads((HERE / "hashes.json").read_text())
    files = [HERE / f for f in ("records.json", "cli.json", "controls.json", "declarations.json",
                                 "capture.py", "cli.py")]
    files.append(ROOT / "validation/api_migration_compare.py")
    require(hashes == {p.name: digest(p) for p in files}, "changed evidence or reader")
    runs = json.loads((HERE / "records.json").read_text())
    require(set(runs) == set(REVISIONS), "run coverage")
    for key, run in runs.items():
        require(run["revision"].startswith("b60760fa" if key == "live" else key), key)
        check_run(run, api.STEP9_OLD if key == REVISIONS[0] else api.STEP9_NEW)
    require(runs["live"]["sources"] == {p: digest(ROOT / p) for p in SOURCES}, "live sources")
    result = check_delta(*(runs[k] for k in REVISIONS))
    require(api.same(result, json.loads((HERE / "controls.json").read_text())), "different controls")
    repeat(runs["live"]["repeat"], runs["live"])
    if len(sys.argv) == 2:
        repeat(capture(Path(sys.argv[1]), ROOT), runs["live"])
    print("68.6 verified")


if __name__ == "__main__":
    main()
