#!/bin/sh
# FX2: the unit's testsets run against 2f4c92c's package (its suite file replaced by this unit's for the run, then restored)
. /tmp/claude-octopus-s9d/FX2/env.sh
B=/tmp/claude-octopus-s9d/FX2/wt-2f4c92c
cd $B
numactl --physcpubind=32-35 $JL --project=. --threads=4 test/run_extracted_testsets.jl \
  "A formed design is memoized and a dual's takes its value from the memo: identical bends form once, a changed value forms again, the bound evicts (plan step 9d fix unit FX2)" \
  "The bend's design excess is cancellation-free at b0 = 2h as well (F-161)" \
  "Cancellation-free longitudinal updates for the curved drift, the bend and the solenoid" \
  "The bend map is cancellation-free as b0 goes to zero" \
  "A straight lattice magnet compiles with no bend map (plan step 7 (a))" \
  > /tmp/claude-octopus-s9d/FX2/out/extracted_on_2f4c92c.log 2>&1
cp /tmp/claude-octopus-s9d/FX2/elements_tracking_2f4c92c.bak $B/test/suite/elements_tracking.jl
echo restored
