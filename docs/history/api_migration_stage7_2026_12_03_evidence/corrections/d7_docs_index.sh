#!/bin/bash
# 7D close checks, part 2: the docs index replica (bare Julia, the suite's rule copied from core.jl), then the
# ledger's trailing whitespace normalized (the three 7A lines the coordinator normalized in the evidence copy).
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
cd $REPO || exit 2
D=$S7/d
run_logged d_docs_index $D/docs_index_7d.log julia --startup-file=no /tmp/claude-320114/api_migration/check_docs_index.jl
grep -E "VERDICT|unindexed|dangling|stale" $D/docs_index_7d.log >> $RUNS
sed -i 's/[[:space:]]*$//' $RUNS
echo D7-DONE
