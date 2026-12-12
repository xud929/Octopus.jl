#!/bin/sh
# run_red_first.sh <tree dir> <output file> (unit F2, 2026-12-12): f2_red_first.jl in the tree given, pinned to NUMA node 0,
# in F2's depot; the output headed by the command and the tree.
tree=$1; out=$2
E=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a2229ba48ab568d36/docs/history/simplification_batch_s3_2026_12_12_evidence/F2
echo "# numactl --cpunodebind=0 --membind=0 jl-F2 --project=. --threads=4 probes/f2_red_first.jl, run in $tree; $(date -Iseconds)" > $out
cd $tree && numactl --cpunodebind=0 --membind=0 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-F2 --project=. --threads=4 $E/probes/f2_red_first.jl 2>&1 | grep -v '^\s*[┌│└]' >> $out
