#!/bin/sh
# run_red_base.sh <tree> <log>: unit U1a's new testsets run against a tree's src/ (the red-first check: on the base
# 7931719 every new testset must fail), the tree's test/suite holding U1a's common.jl and rounding_float*.jl, through
# the extracted runner (test/run_extracted_testsets.jl), pinned to NUMA node 0, 4 threads.
tree="$1"; log="$2"
cd "$tree" || exit 2
{
  echo "# cd $tree; numactl --cpunodebind=0 --membind=0 jl-U1a --project=. --threads=4 test/run_extracted_testsets.jl <the U1a titles>"
  echo "# start: $(date -Is)"
} > "$log"
numactl --cpunodebind=0 --membind=0 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1a \
  --project=. --threads=4 test/run_extracted_testsets.jl \
  "The rounding reader's constants, metric, members, element-boundary scale and survival check (the rounding simplification batch, unit U1a)" \
  "The rounding reader's red witnesses: G, the untouched check, the metric's scale, a stale declaration, a closed row, a failed verification (the rounding simplification batch, unit U1a)" \
  "Every concrete track op of Octopus appears in the compiled line of an instance of the rounding set (the rounding simplification batch, unit U1a)" \
  "The declared classes in Float64: each reached inside and outside its guard, its rows open, its witness beyond C_A(P) max(envX, 1) (the rounding simplification batch, unit U1a)" \
  "The rounding reader judges every Float32 instance of the set: G, X with C_A(P), the untouched check and the declared classes (the rounding simplification batch, unit U1a)" \
  >> "$log" 2>&1
echo "# end: $(date -Is) exit $?" >> "$log"
