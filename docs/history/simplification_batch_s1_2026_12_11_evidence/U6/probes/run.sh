#!/bin/sh
# U6: run a Julia script pinned to NUMA node 1 (cores 48-63 and SMT siblings 112-127) through U6's wrapper, from the worktree.
# usage: sh run.sh <threads> <script> [args...]
T=$1; shift
cd /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a41deacb78b818707 || exit 1
exec numactl --physcpubind=48-63,112-127 --membind=1 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-U6 --project=. --threads=$T "$@"
