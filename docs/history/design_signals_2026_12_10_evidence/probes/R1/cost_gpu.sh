#!/bin/sh
NEW=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ae96c90ae6b9200e1
BASE=/tmp/claude-octopus-s9b/R1/base
JN=/cfs/ad/dxu/Library/Julia/Octopus/result/step9b_2026_12_09/bin/jl-R1
JB=/tmp/claude-octopus-s9b/R1/bin/jl-R1base
P=/tmp/claude-octopus-s9b/R1/probes/cost.jl
OUT=/tmp/claude-octopus-s9b/R1/cost_gpu.log
L=/tmp/claude-octopus-s9b/gpu.lock
for pair in 1 2 3 4 5; do
  for cfg in "dba exact cuda 1000000 20 3 f64" "dba dk cuda 1000000 20 3 f64" "cell exact cuda 1000000 10 3 f64" "cell dk cuda 1000000 10 3 f64" "dba dk cuda 1000000 20 3 f32" "cell dk cuda 1000000 10 3 f32"; do
    echo "PAIR $pair base $cfg" >> $OUT
    (cd $BASE && flock $L numactl --physcpubind=20-23 --membind=0 $JB --project=. --threads=4 $P $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
    echo "PAIR $pair new $cfg" >> $OUT
    (cd $NEW && flock $L numactl --physcpubind=20-23 --membind=0 $JN --project=. --threads=4 $P $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
  done
done
echo "COST GPU DONE" >> $OUT
