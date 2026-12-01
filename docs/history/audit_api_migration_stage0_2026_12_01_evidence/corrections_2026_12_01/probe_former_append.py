#!/usr/bin/env python3
"""The former instrument (e08ff2f9, RunArtifact append=true) run twice into one
out= directory (review lead R1-3): compare the two runs' records.

Usage, from the repository root:
  python3 -I docs/history/audit_api_migration_stage0_2026_12_01_evidence/corrections_2026_12_01/probe_former_append.py
Reads former_instrument_append/run1 (the first run's records, copied before the
second run) and run2 (the same files after the second run); its output is
former_instrument_append_probe.txt. The command, both times:
  julia --startup-file=no --project=. --threads=4 <former instrument> backend=cpu threads=4 precision=64 case=ws_derived n=257 turns=3 repeats=1 out=<one directory>
"""
import os
import tomllib

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "former_instrument_append")
for label in ("bare", "artifact"):
    a, b = (tomllib.loads(open(os.path.join(HERE, run, f"ws_derived_Float64_{label}_rank0.toml")).read()) for run in ("run1", "run2"))
    print(f"{label}: final digests run1 {a['final_hashes']} run2 {b['final_hashes']}; records identical {a == b}")
    if label == "artifact":
        for key in ("current_turn", "start_turn", "turns"):
            print(f"   outputs.execution.{key}: run1 {a['outputs']['execution'][key]} run2 {b['outputs']['execution'][key]}")
        print(f"   outputs.turn_modulation entries: run1 {len(a['outputs']['turn_modulation'])} run2 {len(b['outputs']['turn_modulation'])}")
        for key in ("losses", "luminosity", "moments"):
            print(f"   outputs.{key} equal: {a['outputs'][key] == b['outputs'][key]}")
        for run, v in (("run1", a), ("run2", b)):
            r = [x["values"] for x in v["receipts"] if x["consumer"] == "run_artifact_output"]
            print(f"   {run} run_artifact_output receipt: append {r[0]['append']}, continued {r[0]['continued']}, execution {r[0]['execution']}")
