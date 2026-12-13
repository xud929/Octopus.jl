#!/bin/bash
# run_logged.sh <log> <julia args...> (reviewer RV3, 2026-12-13): runs RV3's julia wrapper on the worktree's tree, NUMA
# node 1, with the header the session's rules ask for (the command, the tree, the pinning, the GPU's co-tenants before
# and after). A ForwardDiff scratch environment is stacked on the load path (a test-only dependency --project=. cannot
# resolve). Run from the worktree's root. RV3_PROJECT=<dir> RV3_LABEL=<label> run it against an exported tree instead.
log="$1"; shift
wt=$(pwd)
proj="${RV3_PROJECT:-.}"
label="${RV3_LABEL:-$(git -C "$wt" rev-parse --short HEAD)}"
{
  echo "# JULIA_LOAD_PATH=@:/tmp/claude-octopus-sb4/RV3/fdenv:@stdlib numactl --cpunodebind=1 --membind=1 jl-RV3 --project=$proj $*"
  echo "# tree: $label (worktree HEAD $(git -C "$wt" rev-parse --short HEAD)); start $(date -Is); GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$log"
JULIA_LOAD_PATH="@:/tmp/claude-octopus-sb4/RV3/fdenv:@stdlib" numactl --cpunodebind=1 --membind=1 \
  /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-RV3 --project="$proj" "$@" >> "$log" 2>&1
rc=$?
echo "# exit $rc end $(date -Is); GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$log"
exit $rc
