#!/bin/sh
# U1c: run the rounding triage on this worktree's tree and write its output with the command on top.
# usage: run_triage.sh <out file> <mode quick|full> <threads> [extra env K=V ...]
# CPU pinned to NUMA node 1; the GPU shared (the nvidia-smi lines before and after say who else was on it).
out=$1; mode=$2; threads=$3; shift 3
wt=$(cd "$(dirname "$0")/../../../../.." && pwd)
jl=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1c
tree=$(cd "$wt" && git rev-parse --short HEAD)
{
  echo "# cmd: env OCTOPUS_TRIAGE_MODE=$mode OCTOPUS_REQUIRE_GPU_CONTRACT=1 $* numactl --cpunodebind=1 --membind=1 jl-U1c --project=. --threads=$threads validation/rounding_triage.jl (HEAD $tree plus the working tree's validation/rounding_triage.jl); start $(date)"
  echo "# GPU before: $(nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader | tr '\n' ';')"
} > "$out"
cd "$wt" || exit 2
env OCTOPUS_TRIAGE_MODE=$mode OCTOPUS_REQUIRE_GPU_CONTRACT=1 "$@" numactl --cpunodebind=1 --membind=1 "$jl" --project=. --threads=$threads validation/rounding_triage.jl >> "$out" 2>&1
rc=$?
{
  echo "# GPU after: $(nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader | tr '\n' ';')"
  echo "# exit $rc end $(date)"
} >> "$out"
exit $rc
