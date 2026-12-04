#!/bin/bash
# 7D (U4-1), red on the UNFIXED wrapper (HEAD 958ae2f's text): Q1 (bare Julia: a tuple const's left-hand side is an
# Expr the tripwire skips) and the small-size smoke of benchmark_track_cpu.jl through the wrapper as committed
# (BENCH_RANK and BENCH_RANKS absent from the record, the tripwire passing).
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
cd $REPO || exit 2
D=$S7/d
sha256sum validation/api_migration_existing_driver.jl >> $RUNS
run_logged d_q1_tuple_const $D/q1_tuple_const.log julia --startup-file=no -e 'e = Meta.parseall("const A, B = 1, 2").args[end]; println(e.head, " ", typeof(e.args[1].args[1]), " ", e.args[1].args[1])'
cat $D/q1_tuple_const.log >> $RUNS
rm -rf $D/wrapper_red_unfixed
run_logged d_wrapper_red_unfixed $D/wrapper_red_unfixed.log env OCTOPUS_BENCH_N_MACRO=2000 OCTOPUS_BENCH_TURNS=2 OCTOPUS_BENCH_WINDOWS=1 julia --project=. --threads=4 validation/api_migration_existing_driver.jl profiling/benchmark_track_cpu.jl $D/wrapper_red_unfixed
echo "[d_wrapper_red_unfixed] BENCH_RANK lines: $(grep -c '^BENCH_RANK' $D/wrapper_red_unfixed/observations.toml); $(grep '^recorded_consts' $D/wrapper_red_unfixed/observations.toml)" >> $RUNS
echo D2-DONE
