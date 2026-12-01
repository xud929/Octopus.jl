#!/usr/bin/env python3
"""Inventory every execution-receipt consumer and value key of the six archived
numerical arms: the basis of VOLATILE_RECEIPT_FIELDS in
validation/api_migration_compare.py.

Usage, from the repository root:
  python3 -I docs/history/audit_api_migration_stage0_2026_12_01_evidence/comparisons_2026_12_01/inventory_receipts.py <scratch-dir>
Its output is receipt_key_inventory.txt beside it. Per consumer: the receipts
counted over every main-run record of the six arms, each key with the number of
distinct values it takes there and up to four of them. A key whose values are
paths or clocks is a volatile candidate; the comparator's list names each one
it adopts with its reason.
"""
import collections
import glob
import os
import subprocess
import sys
import tomllib

EVIDENCE = "docs/history/audit_api_migration_stage0_2026_12_01_evidence"
ARMS = ("baseline_cpu4", "baseline_cpu1", "baseline_cpu1pool1", "baseline_cuda",
        "baseline_mpi2_resolved", "baseline_mpi3")


def main():
    scratch = sys.argv[1]
    os.makedirs(scratch, exist_ok=True)
    receipts = collections.Counter()
    values = collections.defaultdict(lambda: collections.defaultdict(set))
    records = 0
    for arm in ARMS:
        if not os.path.isdir(os.path.join(scratch, arm)):
            subprocess.run(["tar", "-xzf", os.path.join(EVIDENCE, arm + ".tar.gz"), "-C", scratch], check=True)
        for path in sorted(glob.glob(os.path.join(scratch, arm, "*.toml"))):
            value = tomllib.loads(open(path).read())
            if "final_hashes" not in value:
                continue
            records += 1
            for r in value["receipts"]:
                receipts[r["consumer"]] += 1
                for key, v in r["values"].items():
                    values[r["consumer"]][key].add(repr(v))
    print(f"{records} main-run records over {len(ARMS)} arms: {', '.join(ARMS)}")
    for consumer in sorted(receipts):
        print(f"{consumer}: {receipts[consumer]} receipts")
        for key in sorted(values[consumer]):
            seen = sorted(values[consumer][key])
            shown = ", ".join(s if len(s) <= 60 else s[:57] + "..." for s in seen[:4])
            print(f"    {key}: {len(seen)} distinct; {shown}")


if __name__ == "__main__":
    main()
