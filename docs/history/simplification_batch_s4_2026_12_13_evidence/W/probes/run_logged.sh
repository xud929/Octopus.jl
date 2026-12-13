#!/bin/bash
# run_logged.sh <log> <julia args...> (unit W, the rounding simplification batch's fourth session, 2026-12-13): runs W's
# julia wrapper on the worktree's tree, NUMA node 0 (the GPU's), with the header the session's rules ask for (the
# command, the tree and whether src/ is modified, the pinning, the GPU's co-tenants before and after). With W_FD=1 a
# ForwardDiff scratch environment is stacked on the load path (a test-only dependency --project=. cannot resolve).
# Run from the worktree's root.
log="$1"; shift
wt=$(pwd)
lp=""
[ "${W_FD:-0}" = "1" ] && lp="@:/tmp/claude-octopus-sb4/W/fdenv:@stdlib"
dirty=$(git -C "$wt" status --porcelain src ext | head -c 1)
{
  echo "# ${lp:+JULIA_LOAD_PATH=$lp }numactl --cpunodebind=0 --membind=0 jl-W --project=. $*"
  echo "# tree: $(git -C "$wt" rev-parse --short HEAD)${dirty:+ (src/ or ext/ modified in the working tree)}; start $(date -Is); GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$log"
if [ -n "$lp" ]; then export JULIA_LOAD_PATH="$lp"; fi
numactl --cpunodebind=0 --membind=0 \
  /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-W --project=. "$@" >> "$log" 2>&1
rc=$?
echo "# exit $rc end $(date -Is); GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$log"
exit $rc
