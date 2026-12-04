#!/bin/bash
# 7B chain 1 (matrix row P, then rows 2 and 3; rulings 49, 54): the two MPI environments precompiled and verified
# serially at one rank with pathof(Octopus) printed from inside the rank (NEW must print the checkout, OLD the
# archive); then the preservation instrument's CPU four-thread arms on the NEW tree, explicit (row 2) and attached
# (row 3), each printing pathof(Octopus) into the records' `source`; then the comparators (python, no Julia):
# row 2 vs row 1 (7A's old_cpu4_explicit, reusable: the instrument is byte-identical at HEAD) through the
# declarations, row 3 vs row 2 without declarations (one tree, the route key unread), row 3 vs row 1 through them.
# One Julia process at a time: run_logged refuses when anything is live.
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
A=/tmp/claude-320114/api_migration/old_7e0b74a; ARMS=$S7/arms; B=$S7/b; CMP=$S7/comparisons
ENV_NEW=/tmp/octopus_api_mpi_env; ENV_OLD=/tmp/octopus_api_mpi_env_old
MPIEXECJL=/cfs/ad/dxu/.julia/packages/MPI/iGOlM/bin/mpiexecjl
DECL=$REPO/docs/history/api_migration_stage7_2026_12_03_evidence/comparisons/declarations.json
PROBE='using Octopus, MPI; println("pathof ", pathof(Octopus)); println("ext ", Base.get_extension(Octopus, :OctopusMPIExt)); println("ranks ", MPI.Comm_size(MPI.COMM_WORLD)); println("threads ", Threads.nthreads(:default))'
mkdir -p $B $CMP
cd $REPO || exit 2
run_logged P_mpi_env_new $B/P_mpi_env_new.log $MPIEXECJL --project=$ENV_NEW -n 1 julia --project=$ENV_NEW --threads=4 -e "$PROBE"
grep -E "^pathof|^ext" $B/P_mpi_env_new.log | sed 's/^/P_mpi_env_new (rank 0 of 1, -e probe) /' >> $S7/environment/pathof_by_arm.txt
cd $A || exit 2
run_logged P_mpi_env_old $B/P_mpi_env_old.log $MPIEXECJL --project=$ENV_OLD -n 1 julia --project=$ENV_OLD --threads=4 -e "$PROBE"
grep -E "^pathof|^ext" $B/P_mpi_env_old.log | sed 's/^/P_mpi_env_old (rank 0 of 1, -e probe) /' >> $S7/environment/pathof_by_arm.txt
cd $REPO || exit 2
rm -rf $ARMS/new_cpu4_explicit $ARMS/new_cpu4_attached
run_logged new_cpu4_explicit $ARMS/new_cpu4_explicit.log julia --project=$REPO --threads=4 validation/api_migration_preservation.jl backend=cpu threads=4 mode=numerics precision=both n=1025 turns=3 repeats=7 case=all out=$ARMS/new_cpu4_explicit
grep -E "^source|^project" $ARMS/new_cpu4_explicit/environment_rank0.toml | sed 's/^/new_cpu4_explicit /' >> $S7/environment/pathof_by_arm.txt
run_logged new_cpu4_attached $ARMS/new_cpu4_attached.log julia --project=$REPO --threads=4 validation/api_migration_preservation.jl backend=cpu threads=4 mode=numerics precision=both n=1025 turns=3 repeats=7 case=all route=attached out=$ARMS/new_cpu4_attached
grep -E "^source|^project" $ARMS/new_cpu4_attached/environment_rank0.toml | sed 's/^/new_cpu4_attached /' >> $S7/environment/pathof_by_arm.txt
python3 validation/api_migration_compare.py $ARMS/old_cpu4_explicit $ARMS/new_cpu4_explicit --declare $DECL > $CMP/compare_2.json; ec=$?
echo "[compare_2] exit=$ec $(date -u +%FT%TZ) api_migration_compare.py arms/old_cpu4_explicit arms/new_cpu4_explicit --declare declarations.json -> comparisons/compare_2.json" >> $RUNS
python3 validation/api_migration_compare.py $ARMS/new_cpu4_explicit $ARMS/new_cpu4_attached > $CMP/compare_3.json; ec=$?
echo "[compare_3] exit=$ec $(date -u +%FT%TZ) api_migration_compare.py arms/new_cpu4_explicit arms/new_cpu4_attached (no declarations) -> comparisons/compare_3.json" >> $RUNS
python3 validation/api_migration_compare.py $ARMS/old_cpu4_explicit $ARMS/new_cpu4_attached --declare $DECL > $CMP/compare_3_vs_1.json; ec=$?
echo "[compare_3_vs_1] exit=$ec $(date -u +%FT%TZ) api_migration_compare.py arms/old_cpu4_explicit arms/new_cpu4_attached --declare declarations.json -> comparisons/compare_3_vs_1.json" >> $RUNS
echo B1-DONE
