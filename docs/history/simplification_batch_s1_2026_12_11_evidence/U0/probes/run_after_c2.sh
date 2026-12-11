#!/bin/sh
# U0: the runs after C2 on cores 26-31 (+ siblings 90-95), node 0 (tree 65d772b): the survival check on the table's
# lattice-magnet instances; the patch beyond the angle edge at 100 turns (C5); the census at N = 400 (the suite's count:
# the re-read within a factor 2 of a bound and the costs at N = 400).
W=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a08c932848163dc91
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-U0
P=/tmp/claude-octopus-sb1/U0/probes
O=/tmp/claude-octopus-sb1/U0/out
cd $W || exit 1
PIN="numactl --physcpubind=26-31,90-95 --membind=0"
U0_MODE=survival U0_SET=main U0_N=2000 U0_TAG=surv_table $PIN $J --project=. --threads=12 $P/u0_run.jl > $O/surv_table.out 2>&1
U0_SET=main U0_ONLY='^patch beyond the angle edge$' U0_TURNS=100 U0_N=2000 U0_TAG=c5_patch100 $PIN $J --project=. --threads=12 $P/u0_run.jl > $O/c5_patch100.out 2>&1
U0_SET=main U0_N=400 U0_TAG=c1_n400 $PIN $J --project=. --threads=12 $P/u0_run.jl > $O/c1_n400.out 2>&1
echo "AFTER C2 DONE" >> $O/c1_n400.out
