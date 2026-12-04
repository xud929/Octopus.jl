#!/bin/bash
# 7C (ruling 51): the nine fixtures in order, each through run_fixture.sh (four arms OLD, NEW, NEW, OLD under the
# binding, the live check before every launch, the conditions recorded); a fixture whose arm was refused is rerun as
# a whole by a second invocation of this script with that fixture's name (the first argument list wins when given).
# Then the judge (self-test first) and row 23's comparisons. Usage: bash run_all_fixtures.sh [fixture ...]
T=/cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/timing
FIX=${@:-track_bare track_artifact collide_pic collide_gaussian_pic collide_spectral collide_gaussian parity_ws parity_ss reference_ramp}
for f in $FIX; do
  bash $T/run_fixture.sh $f > $T/fixture_$f.driver.log 2>&1; ec=$?
  echo "fixture $f driver exit=$ec $(date -u +%FT%TZ)"
  if [ $ec -eq 3 ]; then echo "fixture $f REFUSED by the live check: rerun it as a whole"; fi
done
cd /cfs/ad/dxu/Library/Julia/Octopus
python3 $T/judge_timing.py $T --out $T/timing_summary.tsv > $T/judge_timing.log 2>&1; echo "judge exit=$?"
bash $T/compare_row23.sh > $T/compare_row23.log 2>&1; echo "row23 exit=$?"
echo TIMING-ALL-DONE
