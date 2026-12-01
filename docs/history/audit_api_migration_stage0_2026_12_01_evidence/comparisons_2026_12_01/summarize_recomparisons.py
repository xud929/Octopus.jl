#!/usr/bin/env python3
"""Summarize the archived-arm re-comparisons written by run_comparisons.sh.

Usage, from the repository root:
  python3 -I docs/history/audit_api_migration_stage0_2026_12_01_evidence/comparisons_2026_12_01/summarize_recomparisons.py
Prints, per re-comparison JSON: the verdicts, the coordinate count compared and
exact, the compiled-projection statuses, and per consumer whose receipts
differ the number of records affected and every distinct differing receipt
value with its total count on each side. Its output is recompare_summary.txt.
"""
import collections
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
for path in sorted(HERE.glob("recompare_*.json")):
    report = json.loads(path.read_text())
    cases = report["cases"]
    coordinates = [c for case in cases for c in case["coordinates"]]
    print(f"== {path.name}: exit_code {report['exit_code']}, status {report['status']}, "
          f"physics {report['physics_status']}, configuration {report['configuration_status']}, "
          f"relaxation recorded {report['configuration_differences_allowed']}")
    print(f"   roots: old {report['provenance']['old']['root']}  new {report['provenance']['new']['root']}")
    for side in ("old", "new"):
        for env in report["provenance"][side]["environments"]:
            print(f"   {side} {env['file']}: driver {env['driver_sha256'][:8]}, manifest {env['manifest_sha256'][:8]}, "
                  f"process threads {env['threads']}, requested threads {env['config'].get('threads')}")
    print(f"   records {report['records_compared']}, missing {report['missing']}, extra {report['extra']}; "
          f"coordinate arrays {len(coordinates)}, exact {sum(c['exact'] for c in coordinates)}, "
          f"largest difference {max((c['max_abs_difference'] for c in coordinates), default=None)}; "
          f"physical values equal in {sum(c['physical_and_observable_values_equal'] for c in cases)}")
    print(f"   compiled projections: {dict(collections.Counter(c['compiled']['status'] for c in cases))}")
    records = collections.Counter()
    values = collections.defaultdict(lambda: collections.defaultdict(lambda: [0, 0]))
    for case in cases:
        for row in case["configuration"]["differences"]:
            records[row["consumer"]] += 1
            for side, key, total in ((0, "examples_only_in_old", "only_in_old"), (1, "examples_only_in_new", "only_in_new")):
                for example in row[key]:
                    values[row["consumer"]][json.dumps(example["values"], sort_keys=True)][side] += example["count"]
                # The comparator caps its examples; a capped row would undercount here.
                assert sum(e["count"] for e in row[key]) == row[total], (path.name, case["case"], row["consumer"], "examples truncated")
    for consumer in sorted(records):
        print(f"   configuration: {consumer} differs in {records[consumer]} of {len(cases)} records")
        for value, (old, new) in sorted(values[consumer].items()):
            print(f"      {value}: only in old {old}, only in new {new}")
