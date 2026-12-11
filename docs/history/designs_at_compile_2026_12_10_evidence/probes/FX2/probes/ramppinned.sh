#!/bin/sh
# FX2: one pinned ramp run per tree (rampcost.jl: 40 turns, 2000 particles, 4 threads), ABAB.
# usage: ramppinned.sh <outfile> <tree>...
. /tmp/claude-octopus-s9d/FX2/env.sh
out=$1; shift
for r in 1 2; do for t in "$@"; do
  echo "== ramp tree $t rep $r" >> $out
  numactl --physcpubind=20-23 --membind=0 $JL --project=$t --threads=4 $FX2/probes/rampcost.jl >> $out 2>&1
done; done
