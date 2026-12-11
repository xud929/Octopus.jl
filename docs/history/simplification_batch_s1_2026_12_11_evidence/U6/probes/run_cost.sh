#!/bin/sh
# U6: cost.jl interleaved, base tree against the tree with C3o, three rounds each, pinned to core 56 of NUMA node 1,
# one thread. Output: out/cost.out
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-U6
P=/tmp/claude-octopus-sb1/U6/probes/cost.jl
BASE=/tmp/claude-octopus-sb1/U6/basetree
NEW=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a41deacb78b818707
OUT=/tmp/claude-octopus-sb1/U6/out/cost.out
echo "# sh /tmp/claude-octopus-sb1/U6/probes/run_cost.sh (cost.jl, base 65d772b vs the tree with C3o, core 56, 1 thread)" > $OUT
for r in 1 2 3; do
  echo "## round $r" >> $OUT
  TREE=base numactl --physcpubind=56 --membind=1 $J --project=$BASE --threads=1 $P >> $OUT 2>&1
  TREE=new numactl --physcpubind=56 --membind=1 $J --project=$NEW --threads=1 $P >> $OUT 2>&1
done
echo DONE >> $OUT
