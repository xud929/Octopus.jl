#!/bin/sh
# U6: agree.jl in 24 shards (one thread each) on NUMA node 1, the tree with the change; outputs out/agree_<i>.tsv
N=24
i=0
while [ $i -lt $N ]; do
  SHARD=$i NSHARDS=$N sh /tmp/claude-octopus-sb1/U6/run.sh 1 /tmp/claude-octopus-sb1/U6/probes/agree.jl \
     > /tmp/claude-octopus-sb1/U6/out/agree_$i.tsv 2> /tmp/claude-octopus-sb1/U6/out/agree_$i.err &
  i=$((i+1))
done
wait
echo ALL DONE
