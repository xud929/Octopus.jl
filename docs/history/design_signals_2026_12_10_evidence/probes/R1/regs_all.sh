#!/bin/sh
NEW=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ae96c90ae6b9200e1
BASE=/tmp/claude-octopus-s9b/R1/base
JN=/cfs/ad/dxu/Library/Julia/Octopus/result/step9b_2026_12_09/bin/jl-R1
JB=/tmp/claude-octopus-s9b/R1/bin/jl-R1base
OUT=/tmp/claude-octopus-s9b/R1/regs.log
for cfg in "dba dk f32" "dba dk f64" "dba exact f32" "dba exact f64"; do
  set -- $cfg
  (cd $BASE && flock /tmp/claude-octopus-s9b/gpu.lock numactl --physcpubind=24-27 --membind=0 $JB --project=. /tmp/claude-octopus-s9b/R1/probes/regs.jl $1 $2 $3 /tmp/claude-octopus-s9b/R1/regsdir/base_$1_$2_$3 2>&1 | grep "REGS\|ERROR" | sed 's/^/base /' >> $OUT)
  (cd $NEW && flock /tmp/claude-octopus-s9b/gpu.lock numactl --physcpubind=24-27 --membind=0 $JN --project=. /tmp/claude-octopus-s9b/R1/probes/regs.jl $1 $2 $3 /tmp/claude-octopus-s9b/R1/regsdir/new_$1_$2_$3 2>&1 | grep "REGS\|ERROR" | sed 's/^/new /' >> $OUT)
done
echo "REGS DONE" >> $OUT
