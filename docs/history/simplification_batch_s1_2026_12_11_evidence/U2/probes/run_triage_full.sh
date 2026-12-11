#!/bin/sh
# U2: the rounding triage, full mode, both precisions, CUDA, on U2's tree (no probe seam). Pinned to NUMA node 0.
W=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a6f88f34bfcc89806
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U2/triage_full
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-U2
mkdir -p $OUT
cd $W
echo "# cmd: OCTOPUS_TRIAGE_OUT=$OUT OCTOPUS_REQUIRE_GPU_CONTRACT=1 numactl --cpunodebind=0 --membind=0 jl-U2 --project=. --threads=${THREADS:-16} validation/rounding_triage.jl (tree $(cd $W && git rev-parse --short HEAD) + U2's uncommitted diff); start $(date)"
OCTOPUS_TRIAGE_OUT=$OUT OCTOPUS_REQUIRE_GPU_CONTRACT=1 numactl --cpunodebind=0 --membind=0 $J --project=. --threads=${THREADS:-16} validation/rounding_triage.jl 2>&1
echo "# exit $? end $(date)"
