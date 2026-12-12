#!/bin/sh
# U7: run a Julia script pinned to NUMA node 1 through U7's wrapper, from a given project tree.
# usage: TREE=<project dir> sh run.sh <threads> <script> [args...]
T=$1; shift
cd ${TREE:-/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a0b8941c6aa508ff2} || exit 1
exec numactl --cpunodebind=1 --membind=1 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U7 --project=. --threads=$T "$@"
