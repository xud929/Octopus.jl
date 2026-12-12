#!/bin/sh
# run_green_extracted.sh <tree> <log>: unit U1b's new and re-pointed testsets, and the suite's source sweeps, run
# extracted on U1b's own tree (a development checkpoint before the only= runs), pinned to NUMA node 0, 4 threads.
tree="$1"; log="$2"
cd "$tree" || exit 2
{
  echo "# cd $tree; numactl --cpunodebind=0 --membind=0 jl-U1b --project=. --threads=4 test/run_extracted_testsets.jl <the titles>"
  echo "# start: $(date -Is)"
} > "$log"
numactl --cpunodebind=0 --membind=0 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1b \
  --project=. --threads=4 test/run_extracted_testsets.jl \
  "The removed rounding machinery stays removed: no removed symbol and no old metric key under src, test, validation, profiling, examples or ext" \
  "No method grows a Core.Box outside the argued allowlist" \
  "No docstring is detached by comment lines" \
  "The element contract judges G on its own runs, envT measured there: a synthetic CUDA arm beyond 32 x max(envT, 1) is red, a declared member names its row, and the metrics are the new keys only (the rounding simplification batch, unit U1b)" \
  "The drift-kick body's declared class is reached by its kick's content beyond the dipole and a normal gradient, on a surviving magnet, and the route is unchanged (plan step 9b fix unit FXR, R2-1 and R2-5; re-pointed by the rounding simplification batch)" \
  "The drift-kick body's dying instances are seen by the survival check, declare nothing and are judged at the turns they survive (plan step 9d fix unit FX1, R2-1 and R2-4; re-pointed to _lattice_survives by the rounding simplification batch)" \
  "Every CPU/device caller of the element contract reads the rounding verdict or says it checks the tolerance only" \
  "The backends section of current_runtime.md states the rounding rule and points to its readers" \
  "The marker completes the one precision rule: its runtime carries the type, a mismatched beam is refused by name on both backends" \
  "Cross-backend agreement counts ulps in the representation's own type, and NaN payloads do not part (2026-10-18 audit F-103)" \
  "A compiled line's key holds no concrete tuple of more than 32 members, so the keys of two precisions compare in linear time" \
  "A bend with a stored design tracks on the device within the generic rounding rule G (plan step 9d unit SD)" \
  "A pole-face pair is left out only where it is the identity in exact arithmetic (plan step 8)" \
  "A Float32 magnet with every fringe computes in Float32 on both backends" \
  "Strong beam stage-2 neighbour audit (docs/history/audit_strong_beam_element_2026_11_22.md): U1-1..U1-4, U1-7, U2-1, U3-1..U3-3" \
  >> "$log" 2>&1
echo "# end: $(date -Is) exit $?" >> "$log"
