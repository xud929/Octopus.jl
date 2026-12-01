#!/usr/bin/env python3
"""Summarize the corrected instrument's runs archived in green_runs_records.tar.gz.

Usage, from the repository root:
  python3 -I docs/history/audit_api_migration_stage0_2026_12_01_evidence/corrections_2026_12_01/summarize_green_runs.py <scratch-dir>
Its output is green_runs_summary.txt beside it. The archive holds, per run
directory, the environment and every record TOML and _compiled.txt (the .bin
coordinate bytes and .h5 artifacts are omitted; each record carries their
SHA-256). Printed per run: the request, process threads and driver; per record
the policy control (status, requested and counterfactual worker counts, the
counts that moved), whether the counterfactual and every control ended or began
at the run's digests; then, for runs of one case set at different worker
counts, whether final digests and compiled projections agree record by record.
"""
import collections
import glob
import hashlib
import os
import subprocess
import sys
import tomllib

HERE = os.path.dirname(os.path.abspath(__file__))


def main():
    scratch = sys.argv[1]
    os.makedirs(scratch, exist_ok=True)
    subprocess.run(["tar", "-xzf", os.path.join(HERE, "green_runs_records.tar.gz"), "-C", scratch], check=True)
    runs = {}
    for run in sorted(os.listdir(scratch)):
        root = os.path.join(scratch, run)
        envs = sorted(glob.glob(os.path.join(root, "environment_rank*.toml")))
        if not envs:
            continue
        env = tomllib.loads(open(envs[0]).read())
        records = {}
        for path in sorted(glob.glob(os.path.join(root, "*.toml"))):
            value = tomllib.loads(open(path).read())
            if "final_hashes" in value:
                stem = os.path.basename(path)[:-5]
                compiled = os.path.join(root, stem + "_compiled.txt")
                value["_compiled_sha256"] = hashlib.sha256(open(compiled, "rb").read()).hexdigest() if os.path.exists(compiled) else None
                records[stem] = value
        runs[run] = (env, records)
        config = env["config"]
        print(f"== {run}: requested threads {config.get('threads')}, process threads {env['threads']}, "
              f"case {config.get('case')}, precision {config.get('precision')}, n {config.get('n')}, "
              f"repeats {config.get('repeats')}, driver {env['driver_sha256'][:8]}, {len(records)} records")
        rows = collections.Counter()
        for stem, v in records.items():
            pc = v.get("policy_control")
            family = "weak-strong" if v["case"].startswith("ws_") else v["case"].replace("_explicit", "")
            moved = tuple((m["workers"], m["receipts"]) for m in pc.get("moved", [])) if isinstance(pc, dict) else ()
            # An inert control (a one-thread pool) has no counterfactual run.
            same_final = (pc.get("final_digests") == v["final_hashes"]) if isinstance(pc, dict) and "final_digests" in pc else "n/a"
            same_initial = all(c.get("initial_digests") == v["initial_hashes"] for c in v["controls"])
            rows[(family, v["output"], pc.get("status") if isinstance(pc, dict) else pc,
                  pc.get("requested") if isinstance(pc, dict) else None,
                  pc.get("counterfactual") if isinstance(pc, dict) else None, moved, same_final, same_initial)] += 1
        for path in sorted(glob.glob(os.path.join(root, "performance_*.toml"))):
            value = tomllib.loads(open(path).read())
            pc = value.get("policy_control")
            print(f"   {os.path.basename(path)}: {len(value['rows'])} warm rows, policy control {pc}")
        compiled = sorted(glob.glob(os.path.join(root, "*_compiled.txt")))
        if compiled and not records:
            for path in compiled:
                print(f"   {os.path.basename(path)}: sha256 {hashlib.sha256(open(path, 'rb').read()).hexdigest()}")
        for key, n in sorted(rows.items(), key=str):
            print(f"   {n} x {key[0]} output={key[1]}: policy control {key[2]}, requested {key[3]}, "
                  f"counterfactual {key[4]}, moved (workers, receipts) {list(key[5])}, "
                  f"counterfactual final = run final {key[6]}, every control's initial = run initial {key[7]}")
    names = sorted(runs)
    def setting(run):
        # The request except the worker count and the output directory.
        return {k: v for k, v in runs[run][0]["config"].items() if k not in ("threads", "out")}
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            ra, rb = runs[a][1], runs[b][1]
            common = sorted(ra.keys() & rb.keys())
            if not common or setting(a) != setting(b):
                continue
            finals = sum(ra[s]["final_hashes"] == rb[s]["final_hashes"] for s in common)
            compiled = sum(ra[s]["_compiled_sha256"] == rb[s]["_compiled_sha256"] for s in common)
            print(f"== {a} vs {b}: {len(common)} common records, final digests equal {finals}, "
                  f"compiled projections equal {compiled}")


if __name__ == "__main__":
    main()
