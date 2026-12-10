#!/bin/sh
# CI 522's red: mpi.jl hung in "The multi-process seam runs under an MPI launcher" on the 4-vCPU runner.
# Reproduce CI's CPU budget on 76e8c4a in a detached worktree of its own (the main checkout is being integrated):
# every process of the run (the driver, the worker, the MPI ranks) pinned to 4 cores, CUDA hidden, a depot of its own.
cd /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/ci522
echo "START $(date -u +%Y-%m-%dT%H:%M:%SZ) HEAD $(git rev-parse HEAD) affinity 0,1,64,65 (two physical cores and their SMT siblings, as a 4-vCPU runner) pwd $(pwd)"
CUDA_VISIBLE_DEVICES= taskset -c 0,1,64,65 /cfs/ad/dxu/Library/Julia/Octopus/result/step9b_2026_12_09/bin/jl-CI --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=mpi"], julia_args=["--threads=4"])'
echo "EXIT $? $(date -u +%Y-%m-%dT%H:%M:%SZ)"
