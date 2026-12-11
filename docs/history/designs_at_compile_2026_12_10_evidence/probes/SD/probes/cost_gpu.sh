#!/bin/sh
# Per-turn cost on CUDA, ABAB pairs, base (53aa7dc) then new (unit SD's tree), one Julia process per run,
# each run under the GPU lock (plan step 9d unit SD; after plan step 9b's probes/R1/cost_gpu.sh).
NEW=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ac45492dca930cfb9
BASE=/tmp/claude-octopus-s9d/SD/base
J=/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-SD
P=/tmp/claude-octopus-s9d/SD/probes/cost.jl
OUT=/tmp/claude-octopus-s9d/SD/cost_gpu.log
L=/tmp/claude-octopus-s9d/gpu.lock
for pair in 1 2 3; do
  for cfg in "dba exact cuda 1000000 20 3 f64" "dba exact cuda 1000000 20 3 f32" "dba dk cuda 1000000 20 3 f64" "dba dk cuda 1000000 20 3 f32" "cell exact cuda 1000000 10 3 f64" "cell dk cuda 1000000 10 3 f64" "cell dk cuda 1000000 10 3 f32"; do
    echo "PAIR $pair base $cfg" >> $OUT
    (cd $BASE && flock $L numactl --physcpubind=20-23 --membind=0 $J --project=. --threads=4 $P $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
    echo "PAIR $pair new $cfg" >> $OUT
    (cd $NEW && flock $L numactl --physcpubind=20-23 --membind=0 $J --project=. --threads=4 $P $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
  done
done
echo "COST GPU DONE" >> $OUT
