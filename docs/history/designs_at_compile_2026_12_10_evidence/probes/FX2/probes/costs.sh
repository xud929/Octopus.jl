#!/bin/sh
# FX2: the cost probes, pinned (numactl 20-23, node 0), one process per tree, ABAB over the trees given.
# usage: costs.sh <outfile> <tree>...
. /tmp/claude-octopus-s9d/FX2/env.sh
out=$1; shift
for r in 1 2; do for t in "$@"; do
  for p in formtime recompile compilecost freshcost formcost2; do
    echo "== $p tree $t rep $r" >> $out
    numactl --physcpubind=20-23 --membind=0 $JL --project=$t --threads=4 $FX2/probes/$p.jl >> $out 2>&1
  done
done; done
