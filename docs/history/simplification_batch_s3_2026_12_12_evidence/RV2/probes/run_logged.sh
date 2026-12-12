#!/bin/bash
# run_logged.sh <log> <julia args...> (reviewer RV2, 2026-12-12): runs RV2's julia wrapper on the worktree's tree, NUMA
# node 1, with the header the session's rules ask for (the command, the tree, the pinning, the GPU's co-tenants before
# and after). A ForwardDiff scratch environment is stacked on the load path (a test-only dependency --project=. cannot
# resolve). Run from the worktree's root.
log="$1"; shift
wt=$(pwd)
{
  echo "# JULIA_LOAD_PATH=@:/tmp/claude-octopus-sb3/RV2/fdenv:@stdlib numactl --cpunodebind=1 --membind=1 jl-RV2 --project=. $*"
  echo "# tree: $(git -C "$wt" rev-parse --short HEAD); start $(date -Is); GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$log"
JULIA_LOAD_PATH="@:/tmp/claude-octopus-sb3/RV2/fdenv:@stdlib" numactl --cpunodebind=1 --membind=1 \
  /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-RV2 --project=. "$@" >> "$log" 2>&1
rc=$?
echo "# exit $rc end $(date -Is); GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$log"
exit $rc
