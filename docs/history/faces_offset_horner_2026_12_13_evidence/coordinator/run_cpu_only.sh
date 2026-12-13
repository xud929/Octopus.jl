#!/bin/sh
# CI's conditions reproduced (the faces' offset and Horner loop session, 2026-12-13; first written after CI run 528): one
# suite file WHOLE with CUDA hidden (CUDA_VISIBLE_DEVICES empty, so CUDA.functional() is false, as on CI's runners),
# from a detached worktree of the commit, in the given wrapper's depot, on the given NUMA node, 4 threads.
# Usage: run_cpu_only.sh <commit> <file> <wrapper> <worktree dir> <node>
C=$1; F=$2; JL=$3; WT=$4; N=$5
S=/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13
cd /cfs/ad/dxu/Library/Julia/Octopus || exit 2
if [ -d "$WT" ]; then (cd "$WT" && git checkout --detach -q "$C") || exit 2; else git worktree add --detach -q "$WT" "$C" || exit 2; fi
cd "$WT" || exit 2
H=$(git rev-parse --short HEAD)
L=$S/gates/cpu_only_${F}_$H.log
echo "# CUDA_VISIBLE_DEVICES= $(basename $JL) --project=. --threads=4 Pkg.test only=$F, numactl node $N, HEAD $(git rev-parse HEAD), start $(date -u +%FT%TZ)" > $L
CUDA_VISIBLE_DEVICES= numactl --cpunodebind=$N --membind=$N $JL --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$F\"], julia_args=[\"--threads=4\"])" >> $L 2>&1
echo "EXIT $? $(date -u +%FT%TZ)" >> $L
