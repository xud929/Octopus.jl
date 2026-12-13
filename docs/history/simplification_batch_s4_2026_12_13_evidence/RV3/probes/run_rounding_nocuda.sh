#!/bin/bash
# run_rounding_nocuda.sh <exported tree dir> <tree label> (reviewer RV3, 2026-12-13): the two rounding files, one after
# the other, each under the driver (`Pkg.test(test_args=["only=<file>"])`, the structural core beside it) on an exported
# copy of a commit (`git archive <commit> | tar -x -C <dir>`: nothing of RV3's own commits can reach it while it runs),
# CUDA_VISIBLE_DEVICES= (CUDA.functional() false, as on CI's runners), CPU on NUMA node 1, 4 threads, RV3's julia. Run
# from RV3's worktree root (the excerpts land in RV3/out/, the full logs in result/.../RV3/).
dir="$1"; label="$2"
P=docs/history/simplification_batch_s4_2026_12_13_evidence/RV3/probes
for f in rounding_float64 rounding_float32; do
    CUDA_VISIBLE_DEVICES= $P/run_suite.sh "$f" "$dir" "$label"
done
