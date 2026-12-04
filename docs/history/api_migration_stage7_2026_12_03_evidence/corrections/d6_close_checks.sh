#!/bin/bash
# 7D close checks, part 1 (src/ and test/ final): the ten structural sweeps extracted, Architecture integrity first,
# then both metadata validators, the registry snapshot equality and its rewrite (git diff --stat recorded).
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
cd $REPO || exit 2
D=$S7/d
run_logged d_sweeps $D/sweeps_7d_driver.log bash /tmp/claude-320114/api_migration/run_extracted.sh $D/titles_sweeps_7d.txt $D/sweeps_7d.log
grep -E "failed blocks|^exit" $D/sweeps_7d.log >> $RUNS
run_logged d_metrics7 $D/metrics7_7d.log julia --project=. --threads=4 $S7/metrics7.jl 7d write
grep -E "snapshot|validate_|_DEPRECATIONS" $D/metrics7_7d.log | cut -c1-200 >> $RUNS
git -C $REPO diff --stat -- docs/registry_snapshot.md >> $RUNS
echo D6-DONE
