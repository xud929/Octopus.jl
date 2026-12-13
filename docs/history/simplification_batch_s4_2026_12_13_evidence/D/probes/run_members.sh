#!/bin/sh
# run_members.sh <out-name> <tree-dir> <tree-words> (unit D, 2026-12-13): d_members.jl pinned to NUMA node 1 on the tree given.
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/D/$1.out
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-D
PROBE=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a264566ab4ea48d03/docs/history/simplification_batch_s4_2026_12_13_evidence/D/probes/d_members.jl
{
  echo "# command: numactl --cpunodebind=1 --membind=1 jl-D --project=<tree> --threads=4 d_members.jl"
  echo "# tree: $3 ($2), pinned numactl --cpunodebind=1 --membind=1, $(date)"
} > "$OUT"
numactl --cpunodebind=1 --membind=1 "$JL" --project="$2" --threads=4 "$PROBE" >> "$OUT" 2>&1
echo "# done $(date)" >> "$OUT"
