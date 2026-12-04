#!/bin/bash
# 7D (U1-1, U1-2), green on the fixed source: the three red blocks, every other task_selection.jl block, the legacy.jl
# refusal block and the beam_reference.jl ramp block (its two-lattice refusal probe), extracted in one Julia process.
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
cd $REPO || exit 2
D=$S7/d
echo "[d_u1_green] src state: $(git -C $REPO diff --stat -- src/ | tail -1)" >> $RUNS
run_logged d_u1_green $D/u1_green_driver.log bash /tmp/claude-320114/api_migration/run_extracted.sh $D/titles_u1_green.txt $D/u1_green.log
grep -E "failed blocks|^exit" $D/u1_green.log >> $RUNS
echo D5-DONE
