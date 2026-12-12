#!/bin/sh
# F5: cost5.jl interleaved, the base copy (df4f7f0's src) against the F5 tree, three rounds each, pinned to one core
# of NUMA node 1 (core 60), one thread. usage: sh run_cost5.sh <output file>
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-F5
NEW=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a91fe052b93fca35d
BASE=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/F5/basetree
P=$NEW/docs/history/simplification_batch_s3_2026_12_12_evidence/F5/probes/cost5.jl
OUT=$1
echo "# sh run_cost5.sh (probes/cost5.jl, base df4f7f0 copy vs the F5 tree, core 60 of NUMA node 1, 1 thread, 3 rounds)" > $OUT
echo "# load at start: $(cat /proc/loadavg)" >> $OUT
for r in 1 2 3; do
  echo "## round $r" >> $OUT
  TREE=base numactl --physcpubind=60 --membind=1 $J --project=$BASE --threads=1 $P >> $OUT 2>&1
  TREE=new numactl --physcpubind=60 --membind=1 $J --project=$NEW --threads=1 $P >> $OUT 2>&1
done
echo "# load at end: $(cat /proc/loadavg)" >> $OUT
echo DONE >> $OUT
