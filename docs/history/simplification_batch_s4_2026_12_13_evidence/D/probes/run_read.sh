#!/bin/sh
# run_read.sh <out-name> <T> <N> <cpu|both> <scans> [k/m] (unit D, 2026-12-13): d_read.jl pinned to NUMA node 1 through
# unit D's wrapper, from the worktree it is called in, its output under the session's bulk directory; the output's first
# lines are the command, the tree and the pinning.
WT=$(pwd)
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/D/$1.out
shift
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-D
{
  echo "# command: numactl --cpunodebind=1 --membind=1 jl-D --project=. --threads=4 d_read.jl $*"
  echo "# worktree $WT, HEAD $(cd "$WT" && git rev-parse --short HEAD), pinned numactl --cpunodebind=1 --membind=1, $(date)"
  echo "# GPU co-tenants before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$OUT"
numactl --cpunodebind=1 --membind=1 "$JL" --project="$WT" --threads=4 "$WT/docs/history/simplification_batch_s4_2026_12_13_evidence/D/probes/d_read.jl" "$@" >> "$OUT" 2>&1
echo "# GPU co-tenants after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';'), $(date)" >> "$OUT"
