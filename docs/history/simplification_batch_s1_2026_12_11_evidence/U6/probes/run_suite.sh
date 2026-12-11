#!/bin/sh
# U6: one suite file plus the structural core (only=<file>), four threads, pinned to NUMA node 1's cores 48-55 and
# their SMT siblings (core 56 kept free for the cost probe), CPU only (CUDA_VISIBLE_DEVICES empty: the GPU is U0's).
# usage: sh run_suite.sh <file> (no .jl) > out/suite_<file>.out
cd /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a41deacb78b818707 || exit 1
echo "# CUDA_VISIBLE_DEVICES= numactl --physcpubind=48-55,112-119 --membind=1 jl-U6 --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$1\"], julia_args=[\"--threads=4\"])'  (tree: $(git rev-parse HEAD) + working changes)"
date
CUDA_VISIBLE_DEVICES= exec numactl --physcpubind=48-55,112-119 --membind=1 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-U6 --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$1\"], julia_args=[\"--threads=4\"])"
