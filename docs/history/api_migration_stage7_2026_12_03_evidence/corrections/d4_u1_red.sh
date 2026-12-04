#!/bin/bash
# 7D (U1-1, U1-2), red: the edited pins against the UNFIXED source (src/lattice/composition.jl and Machine.jl as at
# HEAD 958ae2f); three blocks extracted in one Julia process.
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
cd $REPO || exit 2
D=$S7/d
echo "[d_u1_red] src state: $(git -C $REPO diff --stat -- src/ | tail -1; echo 'no src diff' )" >> $RUNS
run_logged d_u1_red $D/u1_red_driver.log bash /tmp/claude-320114/api_migration/run_extracted.sh $D/titles_u1_red.txt $D/u1_red.log
grep -E "failed blocks|^exit|Test Summary|passed|failed|errored" $D/u1_red.log | head -20 >> $RUNS
echo D4-DONE
