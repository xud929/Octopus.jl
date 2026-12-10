#!/bin/sh
# ABAB pairs, base (76e8c4a) then new (c9d57f8), pinned to cores 40-43 with memory on NUMA node 1.
NEW=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ae96c90ae6b9200e1
BASE=/tmp/claude-octopus-s9b/R1/base
JN=/cfs/ad/dxu/Library/Julia/Octopus/result/step9b_2026_12_09/bin/jl-R1
JB=/tmp/claude-octopus-s9b/R1/bin/jl-R1base
P=/tmp/claude-octopus-s9b/R1/probes/cost.jl
OUT=/tmp/claude-octopus-s9b/R1/cost_cpu.log
export CUDA_VISIBLE_DEVICES=
for pair in 1 2 3 4 5; do
  for cfg in "dba exact cpu 50000 20 3" "dba dk cpu 50000 20 3" "esr exact cpu 2000 2 3" "esr dk cpu 2000 2 3"; do
    echo "PAIR $pair base $cfg" >> $OUT
    (cd $BASE && numactl --physcpubind=40-43 --membind=1 $JB --project=. --threads=4 $P $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
    echo "PAIR $pair new $cfg" >> $OUT
    (cd $NEW && numactl --physcpubind=40-43 --membind=1 $JN --project=. --threads=4 $P $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
  done
done
echo "COST CPU DONE" >> $OUT
