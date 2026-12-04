#!/bin/bash
# 7B chain 3 (matrix rows 6-10; rulings 49, 54): the preservation instrument's MPI arms through the stage-0 launcher
# form, one file per rank, stage 0's `repeats=3`: row 6 OLD two ranks chunk_aligned (the archive, the OLD env),
# row 7 NEW two ranks explicit, row 8 NEW two ranks attached (the one divided run of stage 5's default route),
# row 9 OLD three ranks balanced, row 10 NEW three ranks balanced; pathof(Octopus) read from every rank's
# environment file (the records' `source`, written by the rank itself); then the comparators (python): 7 vs 6
# and 10 vs 9 through the declarations, 8 vs 7 without (one tree), 8 vs 6 through them. One launcher at a time.
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
A=/tmp/claude-320114/api_migration/old_7e0b74a; ARMS=$S7/arms; B=$S7/b; CMP=$S7/comparisons; ENVD=$S7/environment
ENV_NEW=/tmp/octopus_api_mpi_env; ENV_OLD=/tmp/octopus_api_mpi_env_old
MPIEXECJL=/cfs/ad/dxu/.julia/packages/MPI/iGOlM/bin/mpiexecjl
DECL=$REPO/docs/history/api_migration_stage7_2026_12_03_evidence/comparisons/declarations.json
COMMON="mode=numerics precision=both n=1025 turns=3 repeats=3 case=all"
pathof_ranks() { local arm=$1; for f in $ARMS/$arm/environment_rank*.toml; do grep -E "^source" $f | sed "s|^|$arm $(basename $f) |" >> $ENVD/pathof_by_arm.txt; done; }
# The one-rank verification of row P, corrected (MPI.Init() before the communicator is read; the first probes of
# b1_chain.sh precompiled both environments and printed pathof but read the communicator uninitialised, exit 1).
PROBE='using Octopus, MPI; MPI.Init(); println("pathof ", pathof(Octopus)); println("ext ", Base.get_extension(Octopus, :OctopusMPIExt)); println("ranks ", MPI.Comm_size(MPI.COMM_WORLD), " rank ", MPI.Comm_rank(MPI.COMM_WORLD)); println("threads ", Threads.nthreads(:default))'
cd $REPO || exit 2
run_logged P_verify_mpi_env_new $B/P_verify_mpi_env_new.log $MPIEXECJL --project=$ENV_NEW -n 1 julia --project=$ENV_NEW --threads=4 -e "$PROBE"
grep -E "^pathof|^ext|^ranks" $B/P_verify_mpi_env_new.log | sed 's/^/P_verify_mpi_env_new (rank 0 of 1) /' >> $ENVD/pathof_by_arm.txt
cd $A || exit 2
run_logged P_verify_mpi_env_old $B/P_verify_mpi_env_old.log $MPIEXECJL --project=$ENV_OLD -n 1 julia --project=$ENV_OLD --threads=4 -e "$PROBE"
grep -E "^pathof|^ext|^ranks" $B/P_verify_mpi_env_old.log | sed 's/^/P_verify_mpi_env_old (rank 0 of 1) /' >> $ENVD/pathof_by_arm.txt
cd $A || exit 2
rm -rf $ARMS/old_mpi2_explicit
run_logged old_mpi2_explicit $ARMS/old_mpi2_explicit.log $MPIEXECJL --project=$ENV_OLD -n 2 julia --project=$ENV_OLD --threads=4 validation/api_migration_preservation.jl backend=mpi threads=4 ranks=2 shard=chunk_aligned $COMMON out=$ARMS/old_mpi2_explicit
pathof_ranks old_mpi2_explicit
cd $REPO || exit 2
rm -rf $ARMS/new_mpi2_explicit $ARMS/new_mpi2_attached
run_logged new_mpi2_explicit $ARMS/new_mpi2_explicit.log $MPIEXECJL --project=$ENV_NEW -n 2 julia --project=$ENV_NEW --threads=4 validation/api_migration_preservation.jl backend=mpi threads=4 ranks=2 shard=chunk_aligned $COMMON out=$ARMS/new_mpi2_explicit
pathof_ranks new_mpi2_explicit
run_logged new_mpi2_attached $ARMS/new_mpi2_attached.log $MPIEXECJL --project=$ENV_NEW -n 2 julia --project=$ENV_NEW --threads=4 validation/api_migration_preservation.jl backend=mpi threads=4 ranks=2 shard=chunk_aligned $COMMON route=attached out=$ARMS/new_mpi2_attached
pathof_ranks new_mpi2_attached
cd $A || exit 2
rm -rf $ARMS/old_mpi3_explicit
run_logged old_mpi3_explicit $ARMS/old_mpi3_explicit.log $MPIEXECJL --project=$ENV_OLD -n 3 julia --project=$ENV_OLD --threads=4 validation/api_migration_preservation.jl backend=mpi threads=4 ranks=3 shard=balanced $COMMON out=$ARMS/old_mpi3_explicit
pathof_ranks old_mpi3_explicit
cd $REPO || exit 2
rm -rf $ARMS/new_mpi3_explicit
run_logged new_mpi3_explicit $ARMS/new_mpi3_explicit.log $MPIEXECJL --project=$ENV_NEW -n 3 julia --project=$ENV_NEW --threads=4 validation/api_migration_preservation.jl backend=mpi threads=4 ranks=3 shard=balanced $COMMON out=$ARMS/new_mpi3_explicit
pathof_ranks new_mpi3_explicit
cmp() { local row=$1 old=$2 new=$3; shift 3; python3 validation/api_migration_compare.py $ARMS/$old $ARMS/$new "$@" > $CMP/compare_$row.json; local ec=$?; echo "[compare_$row] exit=$ec $(date -u +%FT%TZ) api_migration_compare.py arms/$old arms/$new $* -> comparisons/compare_$row.json" >> $RUNS; }
cmp 7 old_mpi2_explicit new_mpi2_explicit --declare $DECL
cmp 8 new_mpi2_explicit new_mpi2_attached
cmp 8_vs_6 old_mpi2_explicit new_mpi2_attached --declare $DECL
cmp 10 old_mpi3_explicit new_mpi3_explicit --declare $DECL
echo B3-DONE
