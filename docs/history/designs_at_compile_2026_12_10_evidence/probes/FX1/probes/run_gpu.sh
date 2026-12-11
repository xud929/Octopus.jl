#!/bin/sh
# FX1: run one GPU batch under the shared lock. Usage: run_gpu.sh <script.jl> <list> <out> [ENV=VAL ...]
S=$1; L=$2; O=$3; shift 3
cd /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-acfb32fdf5f578113 || exit 1
env "$@" flock /tmp/claude-octopus-s9d/gpu.lock numactl --physcpubind=24-31 --membind=0 \
    /cfs/ad/dxu/Library/Julia/Octopus/result/step9d_2026_12_10/bin/jl-FX1 --project=. -t 8 "$S" < "$L" > "$O" 2> "$O.err"
echo "EXIT $? $O $(wc -l < "$O")"
