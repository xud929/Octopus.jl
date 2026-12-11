#!/bin/sh
# FX1 checks on this branch's tree, CUDA visible, each under the GPU lock: only=elements_tracking,core,
# contracts_metadata, then validation/tracking_backend_consistency.jl (CPU and CUDA legs, the GPU legs required).
W=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-acfb32fdf5f578113
J=/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-FX1
L=/tmp/claude-octopus-s9d/gpu.lock
O=/tmp/claude-octopus-s9d/FX1/checks
mkdir -p $O
cd $W || exit 1
if [ -z "$SKIP_SUITE" ]; then
  date > $O/only_suite.log
  flock $L numactl --physcpubind=24-31 --membind=0 $J --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=elements_tracking,core,contracts_metadata"], julia_args=["--threads=4"])' >> $O/only_suite.log 2>&1
  echo "EXIT $?" >> $O/only_suite.log
  date >> $O/only_suite.log
fi
if [ -z "$SKIP_VALIDATION" ]; then
  date > $O/backend_consistency.log
  OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate flock $L numactl --physcpubind=24-31 --membind=0 $J --project=. --threads=4 validation/tracking_backend_consistency.jl >> $O/backend_consistency.log 2>&1
  echo "EXIT $?" >> $O/backend_consistency.log
  date >> $O/backend_consistency.log
fi
echo "CHECKS DONE" > $O/done
