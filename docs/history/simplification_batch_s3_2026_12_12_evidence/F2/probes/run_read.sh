#!/bin/sh
# run_read.sh <outdir> <tag> <T> <N> <mode> [label substrings...] (unit F2, 2026-12-12): one f2_read.jl run, pinned to NUMA
# node 0, in F2's depot, its output file headed by the command, the tree and the GPU's co-tenants before and after.
out=$1; tag=$2; shift 2
wt=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a2229ba48ab568d36
tree=${TREE_DIR:-$wt}
jl=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-F2
f=$out/$tag.out
{
  echo "# numactl --cpunodebind=0 --membind=0 jl-F2 --project=. --threads=4 probes/f2_read.jl $* (in $tree); tree $(cd $wt && git rev-parse --short HEAD) (worktree diff: $(cd $wt && git diff --stat HEAD -- src test | tail -n 1)); start $(date -Iseconds)"
  echo "# GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$f"
cd $tree && numactl --cpunodebind=0 --membind=0 $jl --project=. --threads=4 $wt/docs/history/simplification_batch_s3_2026_12_12_evidence/F2/probes/f2_read.jl "$@" >> "$f" 2>&1
echo "# exit $? end $(date -Iseconds); GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$f"
