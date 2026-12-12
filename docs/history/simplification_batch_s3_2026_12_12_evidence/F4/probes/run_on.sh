#!/bin/sh
# run_on.sh <project dir> <tree label> <outfile> <julia args...>: a julia run of unit F4 with --project=<dir>, from that
# directory, CPU on NUMA node 1, 4 threads, the header (command, tree, pinning) first in the output.
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-F4
dir=$1; tree=$2; out=$3; shift 3
cd $dir || exit 1
{
  echo "# (cd $dir) ${F4_ENV_NOTE}numactl --cpunodebind=1 --membind=1 jl-F4 --project=. --threads=4 $*; tree $tree; NUMA node 1; start $(date -Iseconds)"
  numactl --cpunodebind=1 --membind=1 $JL --project=. --threads=4 "$@" 2>&1 | grep -v '^[│┌└]'
  echo "# end $(date -Iseconds)"
} > $out 2>&1
