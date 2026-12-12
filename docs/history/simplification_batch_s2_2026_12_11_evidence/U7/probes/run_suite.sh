#!/bin/sh
# U7: one suite file plus the structural core (only=<file>), four threads, NUMA node 1, CPU only (CUDA_VISIBLE_DEVICES
# empty: the GPU is the session's shared one, U3's for timing). usage: sh run_suite.sh <file.jl> > <out>
cd /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a0b8941c6aa508ff2 || exit 1
echo "# CUDA_VISIBLE_DEVICES= numactl --cpunodebind=1 --membind=1 jl-U7 --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$1\"], julia_args=[\"--threads=4\"])'  (tree: 7931719 + U7's working changes)"
date
t0=$(date +%s)
CUDA_VISIBLE_DEVICES= numactl --cpunodebind=1 --membind=1 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U7 --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$1\"], julia_args=[\"--threads=4\"])"
rc=$?
echo "# exit $rc after $(( ($(date +%s) - t0) / 60 )) min"
date
