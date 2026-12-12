#!/bin/sh
# U7: cost2.jl interleaved, base tree (7931719 copy) against the tree with the scope widened to order 2, three rounds
# each, pinned to core 56 of NUMA node 1, one thread. Output: <evidence>/out/cost2.out
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U7
E=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a0b8941c6aa508ff2/docs/history/simplification_batch_s2_2026_12_11_evidence/U7
P=$E/probes/cost2.jl
BASE=/tmp/claude-octopus-sb2/U7/basetree
NEW=${NEW:-/tmp/claude-octopus-sb2/U7/newtree}
OUT=$E/out/cost2.out
echo "# sh run_cost2.sh (probes/cost2.jl, base 7931719 vs the tree with the scope widened ($NEW), core 56, 1 thread)" > $OUT
echo "# load at start: $(cat /proc/loadavg)" >> $OUT
for r in 1 2 3; do
  echo "## round $r" >> $OUT
  TREE=base numactl --physcpubind=56 --membind=1 $J --project=$BASE --threads=1 $P >> $OUT 2>&1
  TREE=new numactl --physcpubind=56 --membind=1 $J --project=$NEW --threads=1 $P >> $OUT 2>&1
done
echo "# load at end: $(cat /proc/loadavg)" >> $OUT
echo DONE >> $OUT
