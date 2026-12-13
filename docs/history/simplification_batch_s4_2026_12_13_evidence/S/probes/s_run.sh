#!/bin/bash
# s_run.sh (unit S, 2026-12-13): run one probe pinned to NUMA node 1 with S's julia wrapper and write its output with a
# header (the command, the tree, the pinning). Usage: s_run.sh <out file> <probe .jl> [args...]
# Environment: JL (the wrapper; default S's), TREE (the tree to run in; default the current directory).
OUT=$1; shift
JL=${JL:-/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-S}
TREE=${TREE:-$PWD}
cd "$TREE" || exit 2
{
echo "# numactl --cpunodebind=1 --membind=1 $(basename "$JL") --project=. $* (in $TREE)"
echo "# tree: $(git -C "$TREE" rev-parse --short HEAD)$(git -C "$TREE" diff --quiet HEAD -- src ext test || echo ' plus uncommitted changes'); pinned numactl node 1; start $(date -Iseconds)"
} > "$OUT"
numactl --cpunodebind=1 --membind=1 "$JL" --project=. "$@" 2>&1 | grep -v "Warning: CUDA_Runtime_jll\|unsupported combination\|@ CUDA_Runtime_jll\|^│\|^└" >> "$OUT"
echo "# end $(date -Iseconds)" >> "$OUT"
