#!/bin/sh
# F5: grids5.jl in N shards (one thread each) on NUMA node 1 against a given project tree.
# usage: sh run_grids5.sh <project tree> <output dir> [N]
# (the base: result/simplification_batch_s3_2026_12_12/F5/basetree, a copy of df4f7f0's src; the change: the worktree)
TREE=$1; OUT=$2; N=${3:-24}
P=$(dirname "$0")
P=$(cd "$P" && pwd)
mkdir -p "$OUT"
i=0
while [ $i -lt $N ]; do
  ( cd "$TREE" && SHARD=$i NSHARDS=$N numactl --cpunodebind=1 --membind=1 \
      /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-F5 --project=. --threads=1 \
      "$P/grids5.jl" > "$OUT/grids_$i.tsv" 2> "$OUT/grids_$i.err" ) &
  i=$((i+1))
done
wait
echo ALL DONE
