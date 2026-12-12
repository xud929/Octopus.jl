#!/bin/sh
# run_unit_extracted.sh <log>: unit U1a's own testsets of rounding_float64.jl (the constants, metric, members, scale and
# survival; the red witnesses; the op coverage) extracted on U1a's tree (test/run_extracted_testsets.jl), node 0, 4 threads.
log="$1"
cd /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a774a297e320daded || exit 2
{
  echo "# numactl --cpunodebind=0 --membind=0 jl-U1a --project=. --threads=4 test/run_extracted_testsets.jl <U1a's three unit titles>"
  echo "# start: $(date -Is)"
} > "$log"
numactl --cpunodebind=0 --membind=0 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1a \
  --project=. --threads=4 test/run_extracted_testsets.jl \
  "The rounding reader's constants, metric, members, element-boundary scale and survival check (the rounding simplification batch, unit U1a)" \
  "The rounding reader's red witnesses: G, the untouched check, the metric's scale, a stale declaration, a closed row, a failed verification (the rounding simplification batch, unit U1a)" \
  "Every concrete track op of Octopus appears in the compiled line of an instance of the rounding set (the rounding simplification batch, unit U1a)" \
  >> "$log" 2>&1
rc=$?
echo "# end: $(date -Is) exit $rc" >> "$log"
