#!/bin/bash
# red_causes.sh <log> (unit W, 2026-12-13; review lead RV3-15): the new testset "The strong beam's declared causes ..."
# run extracted against f6f610cf's src (its tree exported by `git archive` into /tmp/claude-octopus-sb4/W/red, this
# tree's test/suite/elements_tracking.jl and common.jl copied in), W's julia wrapper, NUMA node 0.
log="$1"
red=/tmp/claude-octopus-sb4/W/red
title="The strong beam's declared causes: the near-round difference on px and py, the wide core on x, px, y, py and pz (the rounding simplification batch's fourth session, unit W)"
{
  echo "# numactl --cpunodebind=0 --membind=0 jl-W --project=$red --threads=4 $red/test/run_extracted_testsets.jl \"$title\""
  echo "# tree: f6f610cf's src (exported to $red), the working tree's tests after it; start $(date -Is)"
} > "$log"
numactl --cpunodebind=0 --membind=0 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-W \
  --project="$red" --threads=4 "$red/test/run_extracted_testsets.jl" "$title" >> "$log" 2>&1
echo "# exit $? end $(date -Is)" >> "$log"
