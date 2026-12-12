#!/bin/sh
# collect.sh (unit F2, 2026-12-12): the evidence of F2/out/ from the bulk outputs under result/: the declared re-reads
# copied whole (each under 125 kB), the guard scans summarised one line per instance (f2_summary.py; the raw scans,
# 200 to 280 kB each, stay under result/simplification_batch_s3_2026_12_12/F2/), the bounds tables (f2_bounds.py) of
# the base and of F2's tree; trailing whitespace stripped.
E=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a2229ba48ab568d36/docs/history/simplification_batch_s3_2026_12_12_evidence/F2
R=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/F2
mkdir -p $E/out
for f in $R/base/declared_*.out; do cp $f $E/out/base_$(basename $f); done
for f in $R/new/declared_*.out $R/new/beyond_*.out $R/new/newrows_*.out; do cp $f $E/out/new_$(basename $f); done
for f in $R/base/scan_*.out; do
  { echo "# python3 -I probes/f2_summary.py result/simplification_batch_s3_2026_12_12/F2/base/$(basename $f) (its run's header below)"; head -n 3 $f; python3 -I $E/probes/f2_summary.py $f; } > $E/out/summary_base_$(basename $f)
done
{ echo "# python3 -I probes/f2_bounds.py on the base's declared re-reads (df4f7f0, 400 and 2000 particles, both precisions; a merged declaration is one group on the base)"; python3 -I $E/probes/f2_bounds.py $R/base/declared_*.out; } > $E/out/bounds_base.out
{ echo "# python3 -I probes/f2_bounds.py on F2's tree's declared re-reads (400 and 2000 particles, both precisions; per cause)"; python3 -I $E/probes/f2_bounds.py $R/new/declared_*.out; } > $E/out/bounds_new.out
sed -i 's/[ \t]*$//' $E/out/*.out
