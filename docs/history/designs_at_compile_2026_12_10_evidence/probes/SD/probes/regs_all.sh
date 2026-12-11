#!/bin/sh
# Registers, stack and spills of the fused track kernel, base (53aa7dc) and new (unit SD), each run under the GPU
# lock (plan step 9d unit SD; after plan step 9b's probes/R1/regs_all.sh, with CUDA.jl's own ptxas).
NEW=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ac45492dca930cfb9
BASE=/tmp/claude-octopus-s9d/SD/base
J=/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-SD
OUT=/tmp/claude-octopus-s9d/SD/regs.log
L=/tmp/claude-octopus-s9d/gpu.lock
for cfg in "dba exact f64" "dba exact f32" "dba dk f64" "dba dk f32" "cell exact f64" "cell exact f32" "cell dk f64" "cell dk f32"; do
  set -- $cfg
  (cd $BASE && flock $L numactl --physcpubind=20-23 --membind=0 $J --project=. /tmp/claude-octopus-s9d/SD/probes/regs.jl $1 $2 $3 /tmp/claude-octopus-s9d/SD/regsdir/base 2>&1 | grep "REGS\|ERROR" | sed 's/^/base /' >> $OUT)
  (cd $NEW && flock $L numactl --physcpubind=20-23 --membind=0 $J --project=. /tmp/claude-octopus-s9d/SD/probes/regs.jl $1 $2 $3 /tmp/claude-octopus-s9d/SD/regsdir/new 2>&1 | grep "REGS\|ERROR" | sed 's/^/new /' >> $OUT)
done
echo "REGS DONE" >> $OUT
