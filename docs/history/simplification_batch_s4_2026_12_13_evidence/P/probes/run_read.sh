#!/bin/sh
# run_read.sh <tree> <out-name> <T> <N> <cpu|both> <scans> [k/m] (unit P, 2026-12-13): p_read.jl pinned to NUMA node 0
# through unit P's wrapper, on the tree named (a detached worktree under /tmp), its output under the session's bulk
# directory; the output's first lines are the command, the tree and the pinning, the GPU's co-tenants before and after.
TREE=$1; shift
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/P/$1.out
shift
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-P
PROBE=${PROBE:-$(dirname "$0")/p_read.jl}
{
  echo "# command: numactl --cpunodebind=0 --membind=0 jl-P --project=$TREE --threads=4 p_read.jl $*"
  echo "# tree $TREE, HEAD $(cd "$TREE" && git rev-parse --short HEAD), pinned numactl --cpunodebind=0 --membind=0, $(date)"
  echo "# GPU co-tenants before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$OUT"
numactl --cpunodebind=0 --membind=0 "$JL" --project="$TREE" --threads=4 "$PROBE" "$@" >> "$OUT" 2>&1
echo "# GPU co-tenants after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';'), $(date)" >> "$OUT"
