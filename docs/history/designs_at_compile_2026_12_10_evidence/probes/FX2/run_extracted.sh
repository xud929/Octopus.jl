#!/bin/sh
# FX2: the testsets this unit touched, extracted (a development checkpoint)
. /tmp/claude-octopus-s9d/FX2/env.sh
cd $NEW
numactl --physcpubind=24-31 $JL --project=. --threads=4 test/run_extracted_testsets.jl "$@"
