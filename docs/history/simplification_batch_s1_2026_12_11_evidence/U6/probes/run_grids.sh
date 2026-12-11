#!/bin/sh
# U6: the grids probe in 24 shards (one thread each) on NUMA node 1, base tree 65d772b; outputs out/grids_<i>.tsv
N=24
i=0
while [ $i -lt $N ]; do
  SHARD=$i NSHARDS=$N sh /tmp/claude-octopus-sb1/U6/run.sh 1 /tmp/claude-octopus-sb1/U6/probes/grids.jl \
     > /tmp/claude-octopus-sb1/U6/out/grids_$i.tsv 2> /tmp/claude-octopus-sb1/U6/out/grids_$i.err &
  i=$((i+1))
done
wait
echo ALL DONE
