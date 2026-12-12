#!/bin/bash
# run_f7.sh <log> <julia args...> (unit F7, the rounding simplification batch's third session, 2026-12-12): runs F7's
# julia wrapper on the worktree's tree, NUMA node 1, with the header the session's rules ask for (the command, the tree,
# the pinning, the GPU's co-tenants before and after). Run from the worktree's root.
log="$1"; shift
wt=$(pwd)
{
  echo "# numactl --cpunodebind=1 --membind=1 jl-F7 --project=. $*"
  echo "# tree: $(git -C "$wt" rev-parse --short HEAD)$(git -C "$wt" status --porcelain src | grep -q . && echo ' + src/ working-tree edits'); start $(date -Is); GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$log"
numactl --cpunodebind=1 --membind=1 \
  /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-F7 --project=. "$@" >> "$log" 2>&1
rc=$?
echo "# exit $rc end $(date -Is); GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$log"
exit $rc
