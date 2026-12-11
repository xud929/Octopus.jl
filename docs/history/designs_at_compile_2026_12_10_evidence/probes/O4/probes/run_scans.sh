#!/bin/sh
# O4 phase 1: the rows then the grid, TURNS (default 3), pinned to the unit's cores; run from the worktree.
J=/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-O4
P=/tmp/claude-octopus-s9d/O4/probes
W=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ac726e4659fb7aac9
T=${TURNS:-3}
cd "$W" || exit 1
for s in ${SETS:-rows grid}; do
    date
    SET=$s TURNS=$T numactl --physcpubind=24-31 --membind=0 "$J" -t 8 --project=. "$P/scan.jl" > "$P/scan_${s}_t$T.out" 2>&1
    date
done
