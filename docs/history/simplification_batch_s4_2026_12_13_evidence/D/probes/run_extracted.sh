#!/bin/sh
# run_extracted.sh <out-path> <tree-dir> <title>... (unit D, 2026-12-13): test/run_extracted_testsets.jl of the tree given,
# pinned to NUMA node 1 through unit D's wrapper, on the titles given; the output's first lines the command and the tree.
OUT=$1
TREE=$2
shift 2
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-D
{
  echo "# command: numactl --cpunodebind=1 --membind=1 jl-D --project=$TREE --threads=4 $TREE/test/run_extracted_testsets.jl <titles below>"
  for t in "$@"; do echo "#   $t"; done
  echo "# pinned numactl --cpunodebind=1 --membind=1, $(date)"
} > "$OUT"
cd "$TREE" && numactl --cpunodebind=1 --membind=1 "$JL" --project="$TREE" --threads=4 "$TREE/test/run_extracted_testsets.jl" "$@" >> "$OUT" 2>&1
echo "# exit $? $(date)" >> "$OUT"
