#!/bin/bash
# 7D (U4-1), green on the FIXED wrapper: the parse check (bare Julia), the track smoke (BENCH_RANK, BENCH_RANKS
# recorded), the collide smoke (BENCH_RESOLVED recorded by repr), the tripwire shown red on a copy with an injected
# drop, the fixed text copied into the 7e0b74a archive and run there, and the two trees' smokes through the TOML
# comparator. One Julia process at a time through run_logged.
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
cd $REPO || exit 2
D=$S7/d; W=validation/api_migration_existing_driver.jl; OLD=/tmp/claude-320114/api_migration/old_7e0b74a
E7=$REPO/docs/history/api_migration_stage7_2026_12_03_evidence
DECL=$E7/comparisons/declarations.json
run_logged d_wrapper_parse $D/wrapper_parse.log julia --startup-file=no -e 'ex = Meta.parseall(read(ARGS[1], String)); bad = [e for e in ex.args if e isa Expr && e.head in (:error, :incomplete)]; println("parsed ", length(ex.args), " top-level expressions, bad ", length(bad)); isempty(bad) || exit(1)' $W
cat $D/wrapper_parse.log >> $RUNS
rm -rf $D/wrapper_green_track $D/wrapper_green_collide $D/wrapper_tripwire_red $D/wrapper_green_track_old
run_logged d_wrapper_green_track $D/wrapper_green_track.log env OCTOPUS_BENCH_N_MACRO=2000 OCTOPUS_BENCH_TURNS=2 OCTOPUS_BENCH_WINDOWS=1 julia --project=. --threads=4 $W profiling/benchmark_track_cpu.jl $D/wrapper_green_track
echo "[d_wrapper_green_track] $(grep -E '^(BENCH_RANK|BENCH_RANKS|recorded_consts|repr_consts) ' $D/wrapper_green_track/observations.toml | tr '\n' ';')" >> $RUNS
run_logged d_wrapper_green_collide $D/wrapper_green_collide.log env OCTOPUS_BENCH_SOLVER=gaussian OCTOPUS_BENCH_N_ELE=2048 OCTOPUS_BENCH_N_PRO=1024 OCTOPUS_BENCH_SLICES=3 OCTOPUS_BENCH_GRID=32 OCTOPUS_BENCH_REPEATS=2 julia --project=. --threads=4 $W profiling/benchmark_collide_cpu.jl $D/wrapper_green_collide
echo "[d_wrapper_green_collide] $(grep -E '^(BENCH_RANK|BENCH_RANKS|BENCH_RESOLVED|recorded_consts|repr_consts|skipped_globals) ' $D/wrapper_green_collide/observations.toml | tr '\n' ';')" >> $RUNS
# the tripwire shown red: a copy of the fixed wrapper dropping one tuple-declared const from the record (removable marker)
sed 's/^    api_not_data(value) \&\& continue$/    (api_not_data(value) || symbol===:BENCH_RANK) \&\& continue   # INJECTED-DEFECT (7D tripwire red): a tuple-declared const dropped from the record/' $W > $D/wrapper_injected.jl
grep -c "INJECTED-DEFECT" $D/wrapper_injected.jl
run_logged d_wrapper_tripwire_red $D/wrapper_tripwire_red.log env OCTOPUS_BENCH_N_MACRO=2000 OCTOPUS_BENCH_TURNS=2 OCTOPUS_BENCH_WINDOWS=1 julia --project=. --threads=4 $D/wrapper_injected.jl profiling/benchmark_track_cpu.jl $D/wrapper_tripwire_red
echo "[d_wrapper_tripwire_red] $(grep -m1 'miss the driver' $D/wrapper_tripwire_red.log | cut -c1-220)" >> $RUNS
# the one-spelling rule: the fixed wrapper and the edited comparator into the archive, their hashes recorded
cp $W $OLD/$W; cp validation/api_migration_compare.py $OLD/validation/api_migration_compare.py
{ echo "# 7D correction batch (2026-12-04): the two instrument texts edited by the batch, at HEAD and copied into the 7e0b74a archive"
  for f in $W validation/api_migration_compare.py; do echo "$(sha256sum $f | cut -d' ' -f1)  $f  (archive copy: $(sha256sum $OLD/$f | cut -d' ' -f1))"; done; } > $S7/environment/instruments_7d.sha256
cat $S7/environment/instruments_7d.sha256
run_logged d_wrapper_green_track_old $D/wrapper_green_track_old.log env OCTOPUS_BENCH_N_MACRO=2000 OCTOPUS_BENCH_TURNS=2 OCTOPUS_BENCH_WINDOWS=1 julia --project=$OLD --threads=4 $OLD/$W profiling/benchmark_track_cpu.jl $D/wrapper_green_track_old
echo "[d_wrapper_green_track_old] $(grep -E '^(BENCH_RANK|BENCH_RANKS|recorded_consts) ' $D/wrapper_green_track_old/observations.toml | tr '\n' ';') source=$(grep '^source' $D/wrapper_green_track_old/input.toml)" >> $RUNS
python3 validation/api_migration_compare_toml.py $D/wrapper_green_track_old $D/wrapper_green_track --declare $DECL --instrument existing_driver --ignore times,seconds,series,allocated,allocs,cpus,gcs,median,sorted,med_i,source > $D/compare_wrapper_smoke_old_vs_new.json 2> $D/compare_wrapper_smoke_old_vs_new.err; ec=$?
echo "[compare_wrapper_smoke_old_vs_new] exit=$ec $(date -u +%FT%TZ) api_migration_compare_toml.py d/wrapper_green_track_old d/wrapper_green_track --declare --instrument existing_driver --ignore <row 23's timing keys>,source -> d/compare_wrapper_smoke_old_vs_new.json" >> $RUNS
echo "compare exit=$ec"
echo D3-DONE
