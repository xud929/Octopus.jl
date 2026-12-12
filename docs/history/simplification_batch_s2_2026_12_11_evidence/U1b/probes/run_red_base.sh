#!/bin/sh
# run_red_base.sh <tree> <log>: unit U1b's new and re-pointed testsets run against a tree's src/ through the extracted
# runner (test/run_extracted_testsets.jl), pinned to NUMA node 0, 4 threads. The red-first check: <tree> holds the base
# 82f9806's src/ and validation/ (git archive) with U1b's test/ copied in; every testset below must fail there. The
# green run is the same command on U1b's own tree.
tree="$1"; log="$2"
cd "$tree" || exit 2
{
  echo "# cd $tree; numactl --cpunodebind=0 --membind=0 jl-U1b --project=. --threads=4 test/run_extracted_testsets.jl <the U1b titles>"
  echo "# start: $(date -Is)"
} > "$log"
numactl --cpunodebind=0 --membind=0 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1b \
  --project=. --threads=4 test/run_extracted_testsets.jl \
  "The removed rounding machinery stays removed: no removed symbol and no old metric key under src, test, validation, profiling, examples or ext" \
  "The element contract judges G on its own runs, envT measured there: a synthetic CUDA arm beyond 32 x max(envT, 1) is red, a declared member names its row, and the metrics are the new keys only (the rounding simplification batch, unit U1b)" \
  "The drift-kick body's declared class is reached by its kick's content beyond the dipole and a normal gradient, on a surviving magnet, and the route is unchanged (plan step 9b fix unit FXR, R2-1 and R2-5; re-pointed by the rounding simplification batch)" \
  "The drift-kick body's dying instances are seen by the survival check, declare nothing and are judged at the turns they survive (plan step 9d fix unit FX1, R2-1 and R2-4; re-pointed to _lattice_survives by the rounding simplification batch)" \
  "Every CPU/device caller of the element contract reads the rounding verdict or says it checks the tolerance only" \
  "The backends section of current_runtime.md states the rounding rule and points to its readers" \
  >> "$log" 2>&1
echo "# end: $(date -Is) exit $?" >> "$log"
