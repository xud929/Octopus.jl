#!/bin/bash
# 7B chain 5 (matrix rows 17-21; ruling 49): the parity driver at the stage-5 sizes (OCTOPUS_PARITY_N_MACRO=2000
# TURNS=2 REPEATS=2, OCTOPUS_CPU_THREADS=4) on the OLD archive (row 17 ws, row 19 ss: the old tree prints
# `attached skipped` by name) and on the NEW tree (row 18 ws, row 20 ss), then on CUDA on the NEW tree (row 21,
# OCTOPUS_USE_GPU=1, ws and ss; ss is REPORT by construction, read against control_floor). The verdict lines and
# the digest tables are read into comparisons/parity_digests.tsv afterwards. One Julia process at a time.
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
A=/tmp/claude-320114/api_migration/old_7e0b74a; B=$S7/b; PAR=$S7/parity; mkdir -p $PAR
SIZES="OCTOPUS_PARITY_N_MACRO=2000 OCTOPUS_PARITY_TURNS=2 OCTOPUS_PARITY_REPEATS=2"
cd $A || exit 2
run_logged parity_old_ws $PAR/parity_old_ws.log env OCTOPUS_PARITY_CASE=ws OCTOPUS_CPU_THREADS=4 $SIZES julia --project=$A --threads=4 profiling/machine_description_parity.jl
run_logged parity_old_ss $PAR/parity_old_ss.log env OCTOPUS_PARITY_CASE=ss OCTOPUS_CPU_THREADS=4 $SIZES julia --project=$A --threads=4 profiling/machine_description_parity.jl
cd $REPO || exit 2
run_logged parity_new_ws $PAR/parity_new_ws.log env OCTOPUS_PARITY_CASE=ws OCTOPUS_CPU_THREADS=4 $SIZES julia --project=$REPO --threads=4 profiling/machine_description_parity.jl
run_logged parity_new_ss $PAR/parity_new_ss.log env OCTOPUS_PARITY_CASE=ss OCTOPUS_CPU_THREADS=4 $SIZES julia --project=$REPO --threads=4 profiling/machine_description_parity.jl
run_logged parity_new_cuda_ws $PAR/parity_new_cuda_ws.log env OCTOPUS_USE_GPU=1 OCTOPUS_PARITY_CASE=ws $SIZES julia --project=$REPO --threads=4 profiling/machine_description_parity.jl
run_logged parity_new_cuda_ss $PAR/parity_new_cuda_ss.log env OCTOPUS_USE_GPU=1 OCTOPUS_PARITY_CASE=ss $SIZES julia --project=$REPO --threads=4 profiling/machine_description_parity.jl
for f in $PAR/parity_*.log; do grep -E "^machine description parity:|^PARITY |PARITY-ROUTE" $f | sed "s|^|$(basename $f .log) |"; done > $PAR/parity_verdicts.txt
echo B5-DONE
