#!/bin/sh
# FX2: the unit's testsets run against 2f4c92c's package (its suite file replaced by this unit's for the run, then restored)
. /tmp/claude-octopus-s9d/FX2/env.sh
B=/tmp/claude-octopus-s9d/FX2/wt-2f4c92c
cd $B
numactl --physcpubind=32-35 $JL --project=. --threads=4 test/run_extracted_testsets.jl \
  "The drift-kick body is decided at compile on its regime (plan step 9b, unit DK)" \
  "A straight lattice magnet compiles with no bend map (plan step 7 (a))" \
  > /tmp/claude-octopus-s9d/FX2/out/extracted_on_2f4c92c_2.log 2>&1
cp /tmp/claude-octopus-s9d/FX2/elements_tracking_2f4c92c.bak $B/test/suite/elements_tracking.jl
echo restored
