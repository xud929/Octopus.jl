#!/usr/bin/env python3
"""Re-judge the archived CPU numerical arms under the corrected CPU policy rule.

Usage, from the repository root:
  python3 -I docs/history/audit_api_migration_stage0_2026_12_01_evidence/comparisons_2026_12_01/judge_policy_receipts.py <scratch-dir>
Its output is judge_policy_receipts.txt beside it.

The OLD rule (validation/api_migration_preservation.jl before 2026-12-01, line
242) passed a record when ANY :cpu_logical_workers receipt carried the
requested worker count; fixed-count sites (wavefront batch widths, chunk
grids, the 64-chunk luminous fold) satisfy it whatever the policy said.

The NEW rule is consumed_policy_verdict in the corrected instrument, mirrored
here line for line: the same fixture is executed under a counterfactual policy
that differs only in its worker count q; the receipts of the main run that do
not recur under the counterfactual (a multiset difference of worker counts)
are those a policy-reading consumer min(threads, k) recorded. With q > p each
moved count must equal the requested p; with q < p (only offline, below) each
lies in (q, p] and p itself moved. Nothing moved means no consumer read the
policy. Every receipt's pool_threads must equal the process's default pool.

No counterfactual run was archived, so the arms stand in for one another:
- honest request (the arm's own): the counterfactual is an arm that consumed
  a different worker count (baseline_cpu4 <-> baseline_cpu1, baseline_cpu1pool1);
- wrong request (the other count): the defect R1-1 names, a run whose
  policy is ignored, consumes the same count under the counterfactual, so the
  counterfactual is an arm that consumed the same count (baseline_cpu4 for
  itself; baseline_cpu1 <-> baseline_cpu1pool1, also each for itself).
The online instrument uses an adjacent admissible count, q = p + 1 when the
default pool admits it and p - 1 otherwise (a CPU policy must lie in
1:Threads.nthreads(:default)); the wrong-request q below is that value. In the
one-thread process of baseline_cpu1pool1 a request of 4 is refused by the
policy constructor itself, so its wrong-request rows model a defect that
construction already prevents.
"""
import collections
import glob
import hashlib
import os
import subprocess
import sys
import tomllib

EVIDENCE = "docs/history/audit_api_migration_stage0_2026_12_01_evidence"
ARMS = {"baseline_cpu4": 4, "baseline_cpu1": 1, "baseline_cpu1pool1": 1}


def load(root):
    environment = tomllib.loads(open(os.path.join(root, "environment_rank0.toml")).read())
    records = {}
    for path in sorted(glob.glob(os.path.join(root, "*.toml"))):
        value = tomllib.loads(open(path).read())
        if "final_hashes" in value:
            records[os.path.basename(path)] = value
    return environment, records


def counts(receipts):
    return collections.Counter(r["values"]["workers"] for r in receipts if r["consumer"] == "cpu_logical_workers")


def old_rule(receipts, requested):
    return any(r["consumer"] == "cpu_logical_workers" and r["values"]["workers"] == requested for r in receipts)


def new_rule(main, counterfactual, requested, counterfactual_threads, pool):
    """True when the corrected instrument would accept; the reason otherwise."""
    if counterfactual_threads == requested:
        return "the counterfactual must request a different worker count"
    if any(r["values"]["pool_threads"] != pool for r in main if r["consumer"] == "cpu_logical_workers"):
        return "a receipt names a pool other than the process's"
    moved = counts(main) - counts(counterfactual)
    if not moved:
        return "no receipt moved with the policy: no consumer read it"
    if counterfactual_threads > requested:
        return True if set(moved) == {requested} else f"moved counts {sorted(moved)} are not the requested {requested}"
    if all(counterfactual_threads < w <= requested for w in moved) and requested in moved:
        return True
    return f"moved counts {sorted(moved)} are not within ({counterfactual_threads}, {requested}] with {requested} moved"


def family(case):
    return "weak-strong" if case.startswith("ws_") else case.replace("_explicit", "")


def main():
    scratch = sys.argv[1]
    os.makedirs(scratch, exist_ok=True)
    data = {}
    for arm in ARMS:
        if not os.path.isdir(os.path.join(scratch, arm)):
            subprocess.run(["tar", "-xzf", os.path.join(EVIDENCE, arm + ".tar.gz"), "-C", scratch], check=True)
        data[arm] = load(os.path.join(scratch, arm))
    with open(__file__, "rb") as handle:
        print("judge sha256", hashlib.sha256(handle.read()).hexdigest())
    for arm, (environment, records) in data.items():
        histogram = collections.Counter((r["values"]["workers"], r["values"]["pool_threads"]) for v in records.values()
                                        for r in v["receipts"] if r["consumer"] == "cpu_logical_workers")
        print(f"{arm}: {len(records)} records, requested threads {environment['config']['threads']}, "
              f"process threads {environment['threads']}, driver {environment['driver_sha256'][:8]}; "
              f"(workers, pool_threads): count {dict(sorted(histogram.items()))}")
    # (arm judged, request judged, counterfactual arm, counterfactual request, model)
    pairings = [
        ("baseline_cpu4", 4, "baseline_cpu1", 1, "honest request; counterfactual consumed 1"),
        ("baseline_cpu4", 4, "baseline_cpu1pool1", 1, "honest request; counterfactual consumed 1 in a one-thread pool"),
        ("baseline_cpu1", 1, "baseline_cpu4", 4, "honest request; counterfactual consumed 4"),
        ("baseline_cpu1pool1", 1, "baseline_cpu4", 4, "honest request; counterfactual consumed 4"),
        ("baseline_cpu4", 1, "baseline_cpu4", 2, "wrong request, policy ignored: counterfactual (q = p + 1 = 2) consumed 4 as well"),
        ("baseline_cpu1", 4, "baseline_cpu1pool1", 3, "wrong request, policy ignored: counterfactual (q = 3) consumed 1, an independent arm"),
        ("baseline_cpu1", 4, "baseline_cpu1", 3, "wrong request, policy ignored: counterfactual (q = 3) consumed 1, the arm itself"),
        ("baseline_cpu1pool1", 4, "baseline_cpu1", 3, "wrong request, policy ignored: counterfactual (q = 3) consumed 1, an independent arm"),
        ("baseline_cpu1pool1", 4, "baseline_cpu1pool1", 3, "wrong request, policy ignored: counterfactual (q = 3) consumed 1, the arm itself"),
    ]
    for arm, requested, counter_arm, counter_threads, model in pairings:
        environment, records = data[arm]
        counter = data[counter_arm][1]
        assert records.keys() == counter.keys()
        new, old, reasons = collections.Counter(), collections.Counter(), collections.Counter()
        for name, value in sorted(records.items()):
            verdict = new_rule(value["receipts"], counter[name]["receipts"], requested, counter_threads,
                               environment["threads"])
            new[(family(value["case"]), verdict is True)] += 1
            if verdict is not True:
                reasons[verdict] += 1
            old[(family(value["case"]), old_rule(value["receipts"], requested))] += 1
        def tally(table):
            passed = sum(n for (f, ok), n in table.items() if ok)
            by_family = ", ".join(f"{f} {table[(f, True)]}/{table[(f, True)] + table[(f, False)]}"
                                  for f in sorted({f for f, _ in table}))
            return f"pass {passed}/{sum(table.values())} ({by_family})"
        print(f"\n== {arm} judged under threads={requested}, counterfactual {counter_arm} as q={counter_threads}: {model}")
        print(f"   new rule: {tally(new)}")
        print(f"   old rule: {tally(old)}")
        for reason, n in sorted(reasons.items()):
            print(f"   new-rule refusals: {n} x {reason}")


if __name__ == "__main__":
    main()
