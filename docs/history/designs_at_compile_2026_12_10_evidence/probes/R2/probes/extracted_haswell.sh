#!/bin/sh
# R2 addendum: the testsets fix unit FX2 tightened or added, plus the route / warning / derivative testsets it touched,
# extracted on the AVX2 arm's settings (OPENBLAS_CORETYPE=Haswell, julia -C haswell), CUDA hidden; then natively.
. /tmp/claude-octopus-s9d/R2/probes/env.sh
cd "$NEW"
ARM="$1"
OUT=/tmp/claude-octopus-s9d/R2/out/extracted_812_$ARM.log
if [ "$ARM" = haswell ]; then
  set -- -C haswell
  export OPENBLAS_CORETYPE=Haswell
else
  set --
fi
CUDA_VISIBLE_DEVICES="" numactl -C 104-111 $JL "$@" --project=. --threads=4 test/run_extracted_testsets.jl \
  "The bend map is cancellation-free as b0 goes to zero" \
  "Cancellation-free longitudinal updates for the curved drift, the bend and the solenoid" \
  "The bend's design excess is cancellation-free at b0 = 2h as well (F-161)" \
  "A weak bend's z is near its 256-bit result: the path-length excess from the in-plane chord (plan step 9b unit WB)" \
  "A formed design is memoized and a dual's takes its value from the memo: identical bends form once, a changed value forms again, the bound evicts (plan step 9d fix unit FX2)" \
  "The drift-kick body is decided at compile on its regime (plan step 9b, unit DK)" \
  "An order-4 drift-kick body beyond its design-term edge warns at compile and names the nst that brings it inside (plan step 9d)" \
  "A parameter derivative through a stored design, and through b0 = 0 with both signs of the partial (plan step 9d unit SD)" \
  > $OUT 2>&1
echo "exit $?" >> $OUT
