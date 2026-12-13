#!/bin/sh
# run_candidates.sh <out-name> <tree-dir> <tree-words> <T> <cpu|both> <group> [k/m] (unit D, 2026-12-13): d_candidates.jl
# pinned to NUMA node 1 through unit D's wrapper on the tree given (its src/; `<tree-words>` names it: an exported copy
# of a commit reads the main checkout's git, so the commit is stated here), output under the session's bulk directory.
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/D/$1.out
TREE=$2
WORDS=$3
shift 3
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-D
PROBE=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a264566ab4ea48d03/docs/history/simplification_batch_s4_2026_12_13_evidence/D/probes/d_candidates.jl
{
  echo "# command: numactl --cpunodebind=1 --membind=1 jl-D --project=<tree> --threads=4 d_candidates.jl $*"
  echo "# tree: $WORDS ($TREE), pinned numactl --cpunodebind=1 --membind=1, $(date)"
} > "$OUT"
numactl --cpunodebind=1 --membind=1 "$JL" --project="$TREE" --threads=4 "$PROBE" "$@" >> "$OUT" 2>&1
echo "# done $(date)" >> "$OUT"
