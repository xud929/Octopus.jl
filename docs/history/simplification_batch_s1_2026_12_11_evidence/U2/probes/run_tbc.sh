#!/bin/sh
# U2: validation/tracking_backend_consistency.jl with the CUDA arm required, after cuda.jl's rerun (GPU alone), node 0
W=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a6f88f34bfcc89806
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-U2
until [ "$(grep -c exit /tmp/claude-octopus-sb1/U2/suites_progress.out)" -ge 8 ]; do sleep 15; done
cd $W
echo "# cmd: OCTOPUS_RUN_GPU_CONTRACT=1 OCTOPUS_REQUIRE_GPU_CONTRACT=1 numactl --cpunodebind=0 --membind=0 jl-U2 --project=. --threads=4 validation/tracking_backend_consistency.jl (tree c60b55d); start $(date)"
s=$(date +%s)
OCTOPUS_RUN_GPU_CONTRACT=1 OCTOPUS_REQUIRE_GPU_CONTRACT=1 numactl --cpunodebind=0 --membind=0 $J --project=. --threads=4 validation/tracking_backend_consistency.jl 2>&1
echo "# exit $? end $(date) wall $(( $(date +%s) - s )) s"
