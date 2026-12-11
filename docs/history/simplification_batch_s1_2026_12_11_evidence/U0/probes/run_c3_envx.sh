#!/bin/sh
# U0, C3 second pass (tree 65d772b): envX on the case L lines whose need with envX = 1 approached 16 (order 4, and nst 8
# at order 2), N = 400, 1..20 turns, CPU arm, cores 16-25 (+ siblings 80-89), after the first pass ends.
W=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a08c932848163dc91
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-U0
O=/tmp/claude-octopus-sb1/U0/out
until grep -q "kgrid DONE\|LoadError" $O/c3_kgrid.out; do sleep 10; done
cd $W || exit 1
U0_KN=400 U0_KWHICH=caseL U0_KGPU=0 U0_KENVX=1 U0_KONLY='order 4|nst 8 order 2' U0_KTAG=c3_kgrid_envx numactl --physcpubind=16-25,80-89 --membind=0 $J --project=. --threads=20 /tmp/claude-octopus-sb1/U0/probes/u0_kgrid.jl > $O/c3_kgrid_envx.out 2>&1
