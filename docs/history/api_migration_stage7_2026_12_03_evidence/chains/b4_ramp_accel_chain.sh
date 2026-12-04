#!/bin/bash
# 7B chain 4 (matrix rows 12, 13, 14, 16; rulings 49, 50, 54): the ramp instrument on the NEW tree, CPU (row 12;
# one thread by its header, `backend=cpu precision=both turns=6 n=257`), the ramp instrument's CUDA arm on the OLD
# archive (row 13) and on the NEW tree (row 14), the acceleration witness on the NEW tree (row 16); then the TOML
# comparator (python, its self-test first on every invocation) through the declarations: 12 vs 11 (7A's old_ramp_cpu,
# reusable) and 14 vs 13 with --instrument ramp, 16 vs 15 (7A's old_accel) with --instrument acceleration; the
# ignored keys are the volatile ones 7A used (ramp: bytes, driver_sha256, out, seconds, source; acceleration:
# driver_sha256, source). The one-spelling control: row 13 vs the stage-0 ramp_cuda archive (--report-unmet-declarations,
# the archive predating the stage-6 declarations). One Julia process at a time.
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
A=/tmp/claude-320114/api_migration/old_7e0b74a; ARMS=$S7/arms; B=$S7/b; CMP=$S7/comparisons; ENVD=$S7/environment
DECL=$REPO/docs/history/api_migration_stage7_2026_12_03_evidence/comparisons/declarations.json
RAMP_ARCHIVE=/tmp/claude-320114/api_migration/stage7_plan_probe/ramp_cuda
cd $REPO || exit 2
rm -rf $ARMS/new_ramp_cpu $ARMS/new_ramp_cuda $ARMS/new_accel
run_logged new_ramp_cpu $ARMS/new_ramp_cpu.log julia --project=$REPO --threads=4 validation/api_migration_ramp_preservation.jl backend=cpu precision=both turns=6 n=257 out=$ARMS/new_ramp_cpu
grep -E "^source" $ARMS/new_ramp_cpu/environment.toml | sed 's/^/new_ramp_cpu /' >> $ENVD/pathof_by_arm.txt
cd $A || exit 2
rm -rf $ARMS/old_ramp_cuda
run_logged old_ramp_cuda $ARMS/old_ramp_cuda.log julia --project=$A --threads=4 validation/api_migration_ramp_preservation.jl backend=cuda precision=both turns=6 n=257 out=$ARMS/old_ramp_cuda
grep -E "^source" $ARMS/old_ramp_cuda/environment.toml | sed 's/^/old_ramp_cuda /' >> $ENVD/pathof_by_arm.txt
grep -E "^cuda|^device|^backend" $ARMS/old_ramp_cuda/environment.toml | sed 's/^/old_ramp_cuda /' >> $ENVD/cuda_device.txt
cd $REPO || exit 2
run_logged new_ramp_cuda $ARMS/new_ramp_cuda.log julia --project=$REPO --threads=4 validation/api_migration_ramp_preservation.jl backend=cuda precision=both turns=6 n=257 out=$ARMS/new_ramp_cuda
grep -E "^source" $ARMS/new_ramp_cuda/environment.toml | sed 's/^/new_ramp_cuda /' >> $ENVD/pathof_by_arm.txt
grep -E "^cuda|^device|^backend" $ARMS/new_ramp_cuda/environment.toml | sed 's/^/new_ramp_cuda /' >> $ENVD/cuda_device.txt
run_logged new_accel $ARMS/new_accel.log julia --project=$REPO --threads=4 validation/api_migration_acceleration_baseline.jl $ARMS/new_accel
grep -E "^source" $ARMS/new_accel/acceleration_Float64.toml | sed 's/^/new_accel /' >> $ENVD/pathof_by_arm.txt
tcmp() { local row=$1 old=$2 new=$3; shift 3; python3 validation/api_migration_compare_toml.py $old $new "$@" > $CMP/compare_$row.json; local ec=$?; echo "[compare_$row] exit=$ec $(date -u +%FT%TZ) api_migration_compare_toml.py ${old#$S7/} ${new#$S7/} $* -> comparisons/compare_$row.json" >> $RUNS; }
tcmp 12 $ARMS/old_ramp_cpu $ARMS/new_ramp_cpu --declare $DECL --instrument ramp --ignore bytes,driver_sha256,out,seconds,source
tcmp 14 $ARMS/old_ramp_cuda $ARMS/new_ramp_cuda --declare $DECL --instrument ramp --ignore bytes,driver_sha256,out,seconds,source
tcmp 16 $ARMS/old_accel $ARMS/new_accel --declare $DECL --instrument acceleration --ignore driver_sha256,source
tcmp 13_vs_stage0_archive $RAMP_ARCHIVE $ARMS/old_ramp_cuda --declare $DECL --instrument ramp --ignore bytes,driver_sha256,out,seconds,source --report-unmet-declarations
echo B4-DONE
