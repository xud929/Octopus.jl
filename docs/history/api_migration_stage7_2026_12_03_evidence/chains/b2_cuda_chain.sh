#!/bin/bash
# 7B chain 2 (matrix rows 4 and 5; rulings 48, 49, 54): the device probe (CUDA.functional(), device name, driver and
# runtime versions, from a process of the NEW project, into environment/cuda_device.txt); the preservation
# instrument's CUDA arm on the OLD archive (row 4) and on the NEW tree (row 5), stage 0's form
# (`julia --project=<tree> --threads=4 ... backend=cuda mode=numerics precision=both n=1025 turns=3 repeats=7
# case=all`); then the comparators (python): row 5 vs row 4 through the declarations with `--device-floors` =
# the stage-0 baseline_cuda archive (verified against the stage-0 manifest, 205 members) at factor 2, and the
# one-spelling control row 4 vs the stage-0 archive (--report-only, the same floors). The CUDA rule is in the
# record before this chain runs. One Julia process at a time: run_logged refuses when anything is live.
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
A=/tmp/claude-320114/api_migration/old_7e0b74a; ARMS=$S7/arms; B=$S7/b; CMP=$S7/comparisons; ENVD=$S7/environment
ARCHIVE=/tmp/claude-320114/api_migration/stage7_plan_probe/baseline_cuda
DECL=$REPO/docs/history/api_migration_stage7_2026_12_03_evidence/comparisons/declarations.json
cd $REPO || exit 2
run_logged cuda_device_probe $B/cuda_device_probe.log julia --project=$REPO -e 'using CUDA; println("functional ", CUDA.functional()); println("device ", CUDA.name(CUDA.device())); println("driver ", CUDA.driver_version()); println("runtime ", CUDA.runtime_version()); println("capability ", CUDA.capability(CUDA.device())); println("memory_MiB ", round(Int, CUDA.totalmem(CUDA.device())/2^20))'
{ echo "# CUDA device, read from inside a Julia process of the NEW project ($(date -u +%FT%TZ)); the arms' own environment_rank0.toml lines follow per arm"; grep -E "^functional|^device|^driver|^runtime|^capability|^memory" $B/cuda_device_probe.log; } > $ENVD/cuda_device.txt
cd $A || exit 2
rm -rf $ARMS/old_cuda_explicit
run_logged old_cuda_explicit $ARMS/old_cuda_explicit.log julia --project=$A --threads=4 validation/api_migration_preservation.jl backend=cuda mode=numerics precision=both n=1025 turns=3 repeats=7 case=all out=$ARMS/old_cuda_explicit
grep -E "^source|^project" $ARMS/old_cuda_explicit/environment_rank0.toml | sed 's/^/old_cuda_explicit /' >> $ENVD/pathof_by_arm.txt
grep -E "^cuda|^device" $ARMS/old_cuda_explicit/environment_rank0.toml | sed 's/^/old_cuda_explicit /' >> $ENVD/cuda_device.txt
cd $REPO || exit 2
rm -rf $ARMS/new_cuda_explicit
run_logged new_cuda_explicit $ARMS/new_cuda_explicit.log julia --project=$REPO --threads=4 validation/api_migration_preservation.jl backend=cuda mode=numerics precision=both n=1025 turns=3 repeats=7 case=all out=$ARMS/new_cuda_explicit
grep -E "^source|^project" $ARMS/new_cuda_explicit/environment_rank0.toml | sed 's/^/new_cuda_explicit /' >> $ENVD/pathof_by_arm.txt
grep -E "^cuda|^device" $ARMS/new_cuda_explicit/environment_rank0.toml | sed 's/^/new_cuda_explicit /' >> $ENVD/cuda_device.txt
python3 validation/api_migration_compare.py $ARMS/old_cuda_explicit $ARMS/new_cuda_explicit --declare $DECL --device-floors $ARCHIVE --tolerance-factor 2 > $CMP/compare_5.json; ec=$?
echo "[compare_5] exit=$ec $(date -u +%FT%TZ) api_migration_compare.py arms/old_cuda_explicit arms/new_cuda_explicit --declare declarations.json --device-floors stage7_plan_probe/baseline_cuda --tolerance-factor 2 -> comparisons/compare_5.json" >> $RUNS
python3 validation/api_migration_compare.py $ARCHIVE $ARMS/old_cuda_explicit --device-floors $ARCHIVE --tolerance-factor 2 --report-only > $CMP/compare_4_vs_stage0_archive.json; ec=$?
echo "[compare_4_vs_stage0_archive] exit=$ec $(date -u +%FT%TZ) api_migration_compare.py stage7_plan_probe/baseline_cuda arms/old_cuda_explicit --device-floors (same archive) --tolerance-factor 2 --report-only (the one-spelling control of the regenerated OLD CUDA arm; the archive predates the stage-0 corrections: append receipt and absent projections expected) -> comparisons/compare_4_vs_stage0_archive.json" >> $RUNS
echo B2-DONE
