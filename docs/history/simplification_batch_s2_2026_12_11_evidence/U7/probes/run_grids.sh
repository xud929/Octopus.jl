#!/bin/sh
# U7: the order-2 grids probe in 24 shards (one thread each) on NUMA node 1, base tree 7931719 (a copy of its src in
# /tmp/claude-octopus-sb2/U7/basetree); outputs <bulk>/grids/grids_<i>.tsv
E=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a0b8941c6aa508ff2/docs/history/simplification_batch_s2_2026_12_11_evidence/U7
B=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/U7/grids
mkdir -p $B
N=24
i=0
while [ $i -lt $N ]; do
  TREE=/tmp/claude-octopus-sb2/U7/basetree SHARD=$i NSHARDS=$N sh /tmp/claude-octopus-sb2/U7/probes/run.sh 1 $E/probes/grids.jl \
     > $B/grids_$i.tsv 2> $B/grids_$i.err &
  i=$((i+1))
done
wait
echo ALL DONE
