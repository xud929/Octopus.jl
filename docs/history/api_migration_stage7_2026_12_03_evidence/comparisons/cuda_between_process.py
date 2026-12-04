#!/usr/bin/env python3
"""Row 5's diagnosis (API migration stage 7, coordinator amendment 58 to ruling 48): the between-process experiment.

Usage: python3 cuda_between_process.py <compare_5.json> <baseline_cuda archive dir> <arms dir> <cuda_bp dir> [--out TSV]
For every leaf compare_5.json refused (an artifact output leaf of a non-deterministic Float32 record above 2x its
within-process floor), the OLD ensemble is every run and every whole-window repeat control of every OLD process (the
7B arm old_cuda_explicit and the three single-precision processes <case>_old_p1..3) plus the stage-0 archive's run and
whole-window controls where the archive records them (it records none: the archive predates 7A-0), and the NEW
ensemble the same over the NEW processes (new_cuda_explicit and <case>_new_p1..3). Per turn of the leaf's series:
the two ensembles' sizes, medians, minima, maxima and ranges, the gap between them (0 when they overlap), and the
verdict: `device_noise` when they overlap or sit apart by no more than the larger of the two trees' own
between-process ranges, `PHYSICS_FINDING` otherwise (stop and report). The same per turn for each refused case's
luminosity series (`/luminosity/ip/value` of the artifact record), which must agree within its spreads. One TSV row
per leaf or luminosity series and turn; the summary lines name every verdict.
"""
import argparse, json, os, statistics, tomllib

def load(p):
    with open(p, "rb") as f:
        return tomllib.load(f)

def leaf_of(outputs, path):
    node = outputs
    for k in path.strip("/").split("/"):
        node = node[k]
    return [float(v) for v in (node if isinstance(node, list) else [node])]

def ensemble(record_paths, path):
    """{process label: [series of the run, series of whole-window control 1, ...]}"""
    out = {}
    for label, rp in record_paths:
        if not os.path.exists(rp):
            continue
        rec = load(rp)
        series = [leaf_of(rec["outputs"], path)]
        for c in rec.get("controls", []):
            if isinstance(c.get("outputs"), dict) and not c.get("split", False):
                series.append(leaf_of(c["outputs"], path))
        out[label] = series
    return out

def judge(old, new):
    """old, new: {label: [series]} -> per-turn rows."""
    turns = len(next(iter(old.values()))[0])
    rows = []
    for t in range(turns):
        o = [s[t] for ss in old.values() for s in ss]
        n = [s[t] for ss in new.values() for s in ss]
        o_rng, n_rng = max(o) - min(o), max(n) - min(n)
        overlap = max(min(o), min(n)) <= min(max(o), max(n))
        gap = 0.0 if overlap else max(min(n) - max(o), min(o) - max(n))
        allowed = max(o_rng, n_rng)
        verdict = "device_noise" if (overlap or gap <= allowed) else "PHYSICS_FINDING"
        rows.append({"turn": t + 1, "n_old": len(o), "n_new": len(n), "old_processes": len(old), "new_processes": len(new),
                     "median_old": statistics.median(o), "median_new": statistics.median(n), "min_old": min(o), "max_old": max(o),
                     "min_new": min(n), "max_new": max(n), "range_old": o_rng, "range_new": n_rng, "overlap": overlap, "gap": gap,
                     "allowed_gap": allowed, "median_gap": abs(statistics.median(n) - statistics.median(o)), "verdict": verdict})
    return rows

COLS = ("case", "leaf", "turn", "n_old", "n_new", "old_processes", "new_processes", "median_old", "median_new", "min_old", "max_old",
        "min_new", "max_new", "range_old", "range_new", "overlap", "gap", "allowed_gap", "median_gap", "verdict")

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("compare5"); ap.add_argument("archive"); ap.add_argument("arms"); ap.add_argument("bp")
    ap.add_argument("--out", default=None)
    a = ap.parse_args()
    d = json.load(open(a.compare5))
    refused = [(c["case"], o["path"], o) for c in d["cases"] if c.get("device_rule")
               for o in c["device_rule"].get("outputs", []) if not o["accepted"]]
    rows, summary = [], []
    cases = sorted({r[0] for r in refused})
    for record in cases:
        case = record.split("_Float32_")[0]
        old_paths = [("arm:old_cuda_explicit", os.path.join(a.arms, "old_cuda_explicit", record)),
                     ("archive:baseline_cuda", os.path.join(a.archive, record))] + \
                    [(f"old_p{k}", os.path.join(a.bp, f"{case}_old_p{k}", record)) for k in (1, 2, 3)]
        new_paths = [("arm:new_cuda_explicit", os.path.join(a.arms, "new_cuda_explicit", record))] + \
                    [(f"new_p{k}", os.path.join(a.bp, f"{case}_new_p{k}", record)) for k in (1, 2, 3)]
        leaves = [(p, o) for (r, p, o) in refused if r == record] + [("/luminosity/ip/value", None)]
        for path, o in leaves:
            old, new = ensemble(old_paths, path), ensemble(new_paths, path)
            for row in judge(old, new):
                row.update({"case": record.replace("_rank0.toml", ""), "leaf": path})
                rows.append(row)
            worst = max((r["verdict"] for r in rows if r["case"] == record.replace("_rank0.toml", "") and r["leaf"] == path), key=lambda v: v == "PHYSICS_FINDING")
            kind = "refused leaf" if o else "luminosity"
            extra = f" (floor-rule ratio {o['ratio']:.3g}, d {o['max_abs_difference']:.3g})" if o else ""
            summary.append(f"BETWEEN-PROCESS {kind} case={record.replace('_rank0.toml','')} leaf={path}{extra} old_processes={len(old)} new_processes={len(new)} verdict={worst}")
    out = a.out or os.path.join(os.path.dirname(a.compare5), "cuda_between_process.tsv")
    with open(out, "w") as f:
        f.write("\t".join(COLS) + "\n")
        for r in rows:
            f.write("\t".join(f"{r[c]:.10g}" if isinstance(r[c], float) else str(r[c]) for c in COLS) + "\n")
    for line in summary:
        print(line)
    findings = [s for s in summary if s.endswith("PHYSICS_FINDING")]
    print(f"BETWEEN-PROCESS SUMMARY rows={len(rows)} refused_leaves={len(refused)} findings={len(findings)} tsv={out}")
    return 2 if findings else 0

if __name__ == "__main__":
    raise SystemExit(main())
