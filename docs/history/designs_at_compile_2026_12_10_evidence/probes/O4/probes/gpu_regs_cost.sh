#!/bin/sh
# O4 phase 2: registers / stack / spills of the fused drift-kick kernels (DBA and the MAD-X cell, F64 and F32),
# base 11fcb09 (git archive in /tmp/claude-octopus-s9d/O4/base) against this branch's tree, then the per-turn CUDA
# time of the DBA drift-kick ring, ABAB, 3 pairs, each run under the GPU lock (after unit SD's regs_all.sh and
# cost_gpu.sh).
NEW=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ac726e4659fb7aac9
BASE=/tmp/claude-octopus-s9d/O4/base
JB=/tmp/claude-octopus-s9d/O4/jl-O4base
J=/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-O4
P=/tmp/claude-octopus-s9d/O4/probes
OUT=$P/regs_cost.log
L=/tmp/claude-octopus-s9d/gpu.lock
: > $OUT
for cfg in "dba dk f64" "dba dk f32" "cell dk f64" "cell dk f32"; do
  set -- $cfg
  (cd $BASE && flock $L numactl --physcpubind=24-31 --membind=0 $JB --project=. $P/regs.jl $1 $2 $3 $P/regsdir/base 2>&1 | grep "REGS\|ERROR" | sed 's/^/base /' >> $OUT)
  (cd $NEW && flock $L numactl --physcpubind=24-31 --membind=0 $J --project=. $P/regs.jl $1 $2 $3 $P/regsdir/new 2>&1 | grep "REGS\|ERROR" | sed 's/^/new /' >> $OUT)
done
echo "REGS DONE" >> $OUT
for pair in 1 2 3; do
  for cfg in "dba dk cuda 1000000 20 3 f64" "dba dk cuda 1000000 20 3 f32"; do
    echo "PAIR $pair base $cfg" >> $OUT
    (cd $BASE && flock $L numactl --physcpubind=24-31 --membind=0 $JB --project=. --threads=4 $P/cost.jl $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
    echo "PAIR $pair new $cfg" >> $OUT
    (cd $NEW && flock $L numactl --physcpubind=24-31 --membind=0 $J --project=. --threads=4 $P/cost.jl $cfg 2>&1 | grep "RESULT\|CHECK\|LATTICE\|ERROR" >> $OUT)
  done
done
echo "COST GPU DONE" >> $OUT
