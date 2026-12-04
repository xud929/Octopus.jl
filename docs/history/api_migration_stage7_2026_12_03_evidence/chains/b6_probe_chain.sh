#!/bin/bash
# 7B chain 6 (matrix row 22; ruling 53): the fused-tuple refusal probe on the NEW tree, one CUDA process.
source /cfs/ad/dxu/Library/Julia/Octopus/result/api_migration_2026_12_01/stage7/lib.sh
cd $REPO || exit 2
rm -rf $S7/cuda_tuple/out
run_logged cuda_tuple_probe $S7/cuda_tuple/refusal_probe.log julia --project=$REPO --threads=4 $S7/cuda_tuple/refusal_probe.jl $S7/cuda_tuple/out
echo B6-DONE
