#!/bin/sh
# run_probe.sh <probe.jl> <outfile> [env assignments...]: a probe of unit F4 in this worktree, CPU on NUMA node 1,
# 4 threads, the header (command, tree, pinning) first in the output; log lines of warnings filtered out.
WT=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a225c77e58e95337f
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-F4
probe=$1; out=$2; shift 2
cd $WT || exit 1
{
  echo "# $* numactl --cpunodebind=1 --membind=1 jl-F4 --project=. --threads=4 $(basename $probe); tree $(git rev-parse --short HEAD) (diff vs HEAD: $(git diff --stat HEAD -- src | tail -1)); NUMA node 1; start $(date -Iseconds)"
  env "$@" numactl --cpunodebind=1 --membind=1 $JL --project=. --threads=4 $probe 2>&1 | grep -v '^[│┌└]'
  echo "# end $(date -Iseconds)"
} > $out 2>&1
