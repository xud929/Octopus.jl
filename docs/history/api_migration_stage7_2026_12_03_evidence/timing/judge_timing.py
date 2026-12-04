#!/usr/bin/env python3
"""7C judge (API migration stage 7, coordinator ruling 51; plan D7-7).

Usage: python3 judge_timing.py <timing-dir> [--fixtures a,b,...] [--out timing_summary.tsv]
       python3 judge_timing.py --self-test
Reads <timing-dir>/<fixture>_{old1,new1,new2,old2}/observations.toml, the final wrapper's records of the four
consecutive arms (OLD, NEW, NEW, OLD) of one fixture, and judges each fixture on the per-repeat times the wrapper
retains: `times` for the two frozen production drivers (benchmark_track_cpu.jl: the per-window times;
benchmark_collide_cpu.jl: the per-repeat collide times), `seconds[<route>]` per route for the parity driver (judged
route by route: the shared described routes tuple, lattice, machine and the control; `attached` exists on the NEW
tree only and is reported). Per fixture (and per route):
  shift  = median(new1 u new2) / median(old1 u old2) - 1
  spread = max(|median(old1) - median(old2)|, |median(new1) - median(new2)|) / median(all four)
  verdict: BLOCKS when shift > +10 % (the stage stops until diagnosed); reported when spread < shift <= 10 %
  or when shift < -spread (a speedup beyond the spread, reported with its size); noise when |shift| <= spread.
The coordinate fingerprints must be exact across the four arms: `digests`, `lums`, every beam table's
`coordinate_sha256` and `params` (the derived view compared as physics, ruling 19); a difference is a FINDING
reported regardless of timing. The `reference` string differs between the trees by ruling 19 and is not a
fingerprint here (compare_toml.py declares it for row 23). The fixture `reference_ramp` has no retained times
(its driver writes reference_ramp_validation.txt); it is REPORTED from that file by report_ramp(): the F16 ring's
and the FODO line's s/turn stepping and flat on each arm, the stepping ratio new/old (the prepared route's
expected speedup, ruling 37) and the driver's own verdict line. --self-test builds synthetic arms in a temporary
directory and shows each verdict and the fingerprint finding fail and pass (an instrument is finished when it has
been shown failing).
"""
import argparse, json, os, statistics, sys, tempfile, tomllib

TIMING_KEYS = ("times", "seconds", "series", "allocated", "allocs", "cpus", "gcs")
ARMS = ("old1", "new1", "new2", "old2")
FIXTURES = ("track_bare", "track_artifact", "collide_pic", "collide_gaussian_pic", "collide_spectral", "collide_gaussian",
            "parity_ws", "parity_ss")


def load(path):
    with open(path, "rb") as f:
        return tomllib.load(f)


def series(obs, fixture):
    """{route: [times]}: one route '-' for the drivers, the parity driver's routes otherwise."""
    if fixture.startswith("parity"):
        return {route: list(map(float, v)) for route, v in obs["seconds"].items()}
    return {"-": list(map(float, obs["times"]))}


def fingerprints(obs):
    """The exact keys: `digests` and `lums` (per route when the driver records a dict of routes, as the parity driver
    does, so that a route present on one tree only is reported as such and not as a physics difference), every beam
    table's coordinate_sha256 and params."""
    fp = {}
    for key in ("digests", "lums"):
        if key in obs:
            if isinstance(obs[key], dict):
                for route, v in obs[key].items():
                    fp[f"{key}/{route}"] = json.dumps(v, sort_keys=True)
            else:
                fp[key] = json.dumps(obs[key], sort_keys=True)
    for name, value in obs.items():
        if isinstance(value, dict) and "coordinate_sha256" in value:
            fp[f"{name}/coordinate_sha256"] = json.dumps(value["coordinate_sha256"])
            fp[f"{name}/params"] = value.get("params")
    return fp


def judge_series(old1, new1, new2, old2):
    med = statistics.median
    m_old, m_new = med(old1 + old2), med(new1 + new2)
    shift = m_new / m_old - 1.0
    spread = max(abs(med(old1) - med(old2)), abs(med(new1) - med(new2))) / med(old1 + old2 + new1 + new2)
    if shift > 0.10:
        verdict = "BLOCKS"
    elif abs(shift) <= spread:
        verdict = "noise"
    else:
        verdict = "reported"
    return {"n_old": len(old1) + len(old2), "n_new": len(new1) + len(new2), "med_old1": med(old1), "med_new1": med(new1),
            "med_new2": med(new2), "med_old2": med(old2), "med_old": m_old, "med_new": m_new,
            "shift_pct": 100 * shift, "spread_pct": 100 * spread, "verdict": verdict}


def judge_fixture(root, fixture):
    obs = {arm: load(os.path.join(root, f"{fixture}_{arm}", "observations.toml")) for arm in ARMS}
    ser = {arm: series(obs[arm], fixture) for arm in ARMS}
    routes = sorted(set().union(*(s.keys() for s in ser.values())), key=lambda r: (r != "-", r))
    rows = []
    fps = {arm: fingerprints(obs[arm]) for arm in ARMS}
    keys = sorted(set().union(*(f.keys() for f in fps.values())))
    shared = [k for k in keys if all(k in fps[a] for a in ARMS)]
    one_tree = [k for k in keys if k not in shared]
    mismatched = [k for k in shared if len({fps[a][k] for a in ARMS}) != 1]
    fp_ok = not mismatched
    if one_tree:
        print(f"TIMING-NOTE fixture={fixture} fingerprint keys present on one tree only (a route the other driver text lacks), not compared: {one_tree}")
    for route in routes:
        present = [arm for arm in ARMS if route in ser[arm]]
        if present != list(ARMS):
            rows.append({"fixture": fixture, "route": route, "verdict": "reported_one_tree_only", "arms": ",".join(present),
                         "med_new1": statistics.median(ser["new1"].get(route, [float("nan")])),
                         "med_new2": statistics.median(ser["new2"].get(route, [float("nan")])), "fingerprints_equal": fp_ok})
            continue
        row = judge_series(ser["old1"][route], ser["new1"][route], ser["new2"][route], ser["old2"][route])
        row.update({"fixture": fixture, "route": route, "fingerprints_equal": fp_ok})
        rows.append(row)
    return rows, mismatched


def report_ramp(root):
    """The REPORTED fourth fixture: the s/turn table of reference_ramp_validation.txt per arm and the verdict line."""
    out = {}
    for arm in ARMS:
        path = os.path.join(root, f"reference_ramp_{arm}", "reference_ramp_validation.txt")
        if not os.path.exists(path):
            out[arm] = None
            continue
        rows = {}
        verdict = None
        for line in open(path):
            if line.startswith("| F16 ring") or line.startswith("| 40-cell FODO"):
                cells = [c.strip() for c in line.strip().strip("|").split("|")]
                rows[cells[0]] = {"stepping": float(cells[1]), "flat": float(cells[2]), "overhead_per_step": float(cells[3])}
            if "reference ramp validation" in line:
                verdict = line.strip()
        out[arm] = {"rows": rows, "verdict": verdict}
    return out


COLUMNS = ("fixture", "route", "n_old", "n_new", "med_old1", "med_new1", "med_new2", "med_old2", "med_old", "med_new",
           "shift_pct", "spread_pct", "verdict", "fingerprints_equal")


def write_summary(rows, path):
    with open(path, "w") as f:
        f.write("\t".join(COLUMNS) + "\n")
        for r in rows:
            f.write("\t".join(fmt(r.get(c)) for c in COLUMNS) + "\n")


def fmt(v):
    if isinstance(v, float):
        return f"{v:.6g}"
    return "-" if v is None else str(v)


def self_test():
    """Synthetic arms: identical (noise), +15 % (BLOCKS), +5 % with 1 % spread (reported), -8 % (reported, a
    speedup beyond the spread), a changed digest (a FINDING), a parity fixture with an attached route on NEW only."""
    import random
    base = [0.0280, 0.0281, 0.0279, 0.0282, 0.0280, 0.0278, 0.0281]
    def obs(times, digest="aa", lum=1.0e30, sha="s1", params="BeamParams(1.0)"):
        return {"times": times, "digests": [digest] * 7, "lums": [lum] * 7,
                "beam": {"coordinate_sha256": [sha] * 6, "params": params, "reference": "nothing"}}
    def write(root, fixture, arms):
        for arm, o in zip(ARMS, arms):
            d = os.path.join(root, f"{fixture}_{arm}"); os.makedirs(d, exist_ok=True)
            with open(os.path.join(d, "observations.toml"), "w") as f:
                for k, v in o.items():
                    if isinstance(v, dict):
                        continue
                    f.write(f"{k} = {json.dumps(v)}\n")
                for k, v in o.items():
                    if isinstance(v, dict):
                        f.write(f"[{k}]\n" + "".join(f"{kk} = {json.dumps(vv)}\n" for kk, vv in v.items()))
    scale = lambda s: [t * s for t in base]
    with tempfile.TemporaryDirectory() as root:
        write(root, "collide_pic", [obs(base), obs(base), obs(base), obs(base)])
        write(root, "collide_gaussian", [obs(base), obs(scale(1.15)), obs(scale(1.15)), obs(base)])
        write(root, "collide_spectral", [obs(base), obs(scale(1.05)), obs(scale(1.06)), obs(scale(1.01))])
        write(root, "collide_gaussian_pic", [obs(base), obs(scale(0.92)), obs(scale(0.92)), obs(base)])
        write(root, "track_bare", [obs(base), obs(base, digest="bb"), obs(base), obs(base)])
        write(root, "track_artifact", [obs(base), obs(base, sha="s2"), obs(base), obs(base)])
        par = lambda s, attached: {"seconds": {**{r: scale(s) for r in ("tuple", "control", "lattice", "machine")},
                                               **({"attached": scale(s)} if attached else {})},
                                   "digests": {"tuple": [["d"]] * 7}}
        write(root, "parity_ws", [par(1.0, False), par(1.0, True), par(1.0, True), par(1.0, False)])
        results = {}
        for fx in ("collide_pic", "collide_gaussian", "collide_spectral", "collide_gaussian_pic", "track_bare", "track_artifact", "parity_ws"):
            rows, mism = judge_fixture(root, fx)
            results[fx] = ([r["verdict"] for r in rows], mism)
        checks = [
            ("identical arms -> noise", results["collide_pic"][0] == ["noise"] and not results["collide_pic"][1]),
            ("+15 % -> BLOCKS", results["collide_gaussian"][0] == ["BLOCKS"]),
            ("+5 % with 1 % spread -> reported", results["collide_spectral"][0] == ["reported"]),
            ("-8 % -> reported", results["collide_gaussian_pic"][0] == ["reported"]),
            ("changed digest -> finding", results["track_bare"][1] == ["digests"]),
            ("changed coordinate sha -> finding", results["track_artifact"][1] == ["beam/coordinate_sha256"]),
            ("parity: four shared routes judged, attached reported one-tree-only",
             sorted(results["parity_ws"][0]) == sorted(["noise"] * 4 + ["reported_one_tree_only"])),
        ]
        for name, ok in checks:
            print(f"JUDGE-SELF-TEST {'ok' if ok else 'FAIL'}: {name}")
        if not all(ok for _, ok in checks):
            raise SystemExit("judge_timing.py self-test failed")
        print("JUDGE-SELF-TEST passed", len(checks), "checks")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("root", nargs="?")
    p.add_argument("--fixtures", default=",".join(FIXTURES))
    p.add_argument("--out", default=None)
    p.add_argument("--self-test", action="store_true")
    a = p.parse_args()
    self_test()
    if a.self_test or not a.root:
        return 0
    rows, findings, missing = [], {}, []
    for fx in a.fixtures.split(","):
        if not all(os.path.exists(os.path.join(a.root, f"{fx}_{arm}", "observations.toml")) for arm in ARMS):
            missing.append(fx); continue
        r, mism = judge_fixture(a.root, fx)
        rows.extend(r)
        if mism:
            findings[fx] = mism
    out = a.out or os.path.join(a.root, "timing_summary.tsv")
    write_summary(rows, out)
    for r in rows:
        print("TIMING fixture=%s route=%s med_old=%s med_new=%s shift_pct=%s spread_pct=%s verdict=%s fingerprints_equal=%s" % (
            r["fixture"], r["route"], fmt(r.get("med_old")), fmt(r.get("med_new")), fmt(r.get("shift_pct")), fmt(r.get("spread_pct")),
            r["verdict"], r["fingerprints_equal"]))
    for fx, m in findings.items():
        print(f"TIMING-FINDING fixture={fx} fingerprints differ across the four arms: {m}")
    ramp = report_ramp(a.root)
    for arm in ARMS:
        if ramp.get(arm):
            for line, v in ramp[arm]["rows"].items():
                print(f"RAMP-REPORT arm={arm} line={line!r} stepping_s_per_turn={v['stepping']:.3e} flat_s_per_turn={v['flat']:.3e} overhead_per_step={v['overhead_per_step']:.3e}")
            print(f"RAMP-REPORT arm={arm} verdict={ramp[arm]['verdict']}")
    if missing:
        print("TIMING-NOT-RUN fixtures without four arms:", ",".join(missing))
    blocks = [r for r in rows if r["verdict"] == "BLOCKS"]
    print(f"TIMING-SUMMARY rows={len(rows)} blocks={len(blocks)} findings={len(findings)} summary={out}")
    return 2 if (blocks or findings) else 0


if __name__ == "__main__":
    raise SystemExit(main())
