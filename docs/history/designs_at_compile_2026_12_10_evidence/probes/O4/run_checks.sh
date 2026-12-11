#!/bin/sh
# O4 phase 2 checks on this branch's tree, CUDA visible, each under the GPU lock: only=elements_tracking (with the
# drift-kick measurements printed), only=core, only=contracts_metadata, validation/tracking_backend_consistency.jl
# (CPU and CUDA legs, the GPU legs required).
W=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ac726e4659fb7aac9
J=/cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-O4
L=/tmp/claude-octopus-s9d/gpu.lock
O=/tmp/claude-octopus-s9d/O4/checks
mkdir -p $O
cd $W || exit 1
for f in ${FILES:-elements_tracking core contracts_metadata}; do
  date > $O/only_$f.log
  OCTOPUS_DK_PRINT=1 flock $L numactl --physcpubind=24-31 --membind=0 $J --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])" >> $O/only_$f.log 2>&1
  echo "EXIT $?" >> $O/only_$f.log
  date >> $O/only_$f.log
done
if [ -z "$SKIP_VALIDATION" ]; then
  date > $O/backend_consistency.log
  OCTOPUS_REQUIRE_GPU_CONTRACT=1 flock $L numactl --physcpubind=24-31 --membind=0 $J --project=. --threads=4 validation/tracking_backend_consistency.jl >> $O/backend_consistency.log 2>&1
  echo "EXIT $?" >> $O/backend_consistency.log
  date >> $O/backend_consistency.log
fi
echo "CHECKS DONE" > $O/done
