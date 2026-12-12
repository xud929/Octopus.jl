#!/bin/bash
# suites.sh <outdir> <file>... (unit F7): runs each suite file whole, one after another (only=<file>, the driver's
# accounting), through run_f7.sh (NUMA node 1, the GPU's co-tenants in the header). Run from the worktree's root.
E=docs/history/simplification_batch_s3_2026_12_12_evidence/F7
out="$1"; shift
mkdir -p "$out"
for f in "$@"; do
  t0=$(date +%s)
  "$E/probes/run_f7.sh" "$out/suite_$f.out" --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])"
  echo "suite $f exit $? in $(( ($(date +%s) - t0) / 60 )) min"
done
