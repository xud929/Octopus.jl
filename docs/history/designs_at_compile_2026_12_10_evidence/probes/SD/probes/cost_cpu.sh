#!/bin/sh
# Per-turn cost on the CPU (4 threads, Float64), ABAB pairs, base (53aa7dc) then new (unit SD's tree), one Julia
# process per run, pinned to cores 20-23 with memory on NUMA node 0, CUDA hidden (plan step 9d unit SD).
NEW=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ac45492dca930cfb9
BASE=/tmp/claude-octopus-s9d/SD/base
J=/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-SD
P=/tmp/claude-octopus-s9d/SD/probes/cost.jl
OUT=/tmp/claude-octopus-s9d/SD/cost_cpu.log
export CUDA_VISIBLE_DEVICES=
for pair in 1 2 3; do
  for cfg in "dba exact cpu 50000 20 3" "dba dk cpu 50000 20 3" "esr dk cpu 2000 2 3" "esr exact cpu 2000 2 3"; do
    echo "PAIR $pair base $cfg" >> $OUT
    (cd $BASE && numactl --physcpubind=20-23 --membind=0 $J --project=. --threads=4 $P $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
    echo "PAIR $pair new $cfg" >> $OUT
    (cd $NEW && numactl --physcpubind=20-23 --membind=0 $J --project=. --threads=4 $P $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
  done
done
echo "COST CPU DONE" >> $OUT
