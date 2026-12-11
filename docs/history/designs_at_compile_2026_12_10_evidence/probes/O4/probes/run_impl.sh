#!/bin/sh
# O4 phase 2: the implemented kernel's distance from its 256-bit result, rows and grid, 1 and 3 turns
J=/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-O4
P=/tmp/claude-octopus-s9d/O4/probes
W=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ac726e4659fb7aac9
cd "$W" || exit 1
for t in 1 3; do
    for s in rows grid extra; do
        date
        SET=$s TURNS=$t numactl --physcpubind=24-31 --membind=0 "$J" -t 8 --project=. "$P/scan_impl.jl" > "$P/impl_${s}_t$t.out" 2>&1
    done
done
date
