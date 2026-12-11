#!/bin/sh
# O4 phase 2: CPU against CUDA (class_cc.jl) on the rows then the grid, every count, under the GPU lock
J=/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-O4
P=/tmp/claude-octopus-s9d/O4/probes
W=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ac726e4659fb7aac9
cd "$W" || exit 1
for s in ${SETS:-rows grid}; do
    date
    SET=$s flock /tmp/claude-octopus-s9d/gpu.lock numactl --physcpubind=24-31 --membind=0 "$J" -t 8 --project=. "$P/class_cc.jl" > "$P/cc_${s}.out" 2>&1
done
date
