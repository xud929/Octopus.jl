#!/bin/sh
# run_extracted.sh <out-path> <tree-dir> <title>... (unit P, 2026-12-13; after unit D's): test/run_extracted_testsets.jl
# of the tree given, pinned to NUMA node 0 through unit P's wrapper, on the titles given; the output's first lines the
# command, the tree and the GPU's co-tenants.
OUT=$1
TREE=$2
shift 2
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-P
{
  echo "# command: numactl --cpunodebind=0 --membind=0 jl-P --project=$TREE --threads=4 $TREE/test/run_extracted_testsets.jl <titles below>"
  for t in "$@"; do echo "#   $t"; done
  echo "# tree $TREE, HEAD $(cd "$TREE" && git rev-parse --short HEAD), status: $(cd "$TREE" && git status --porcelain | tr '\n' ' ')"
  echo "# pinned numactl --cpunodebind=0 --membind=0, $(date); GPU co-tenants: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$OUT"
cd "$TREE" && numactl --cpunodebind=0 --membind=0 "$JL" --project="$TREE" --threads=4 "$TREE/test/run_extracted_testsets.jl" "$@" >> "$OUT" 2>&1
echo "# exit $? $(date)" >> "$OUT"
