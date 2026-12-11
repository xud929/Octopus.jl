#!/bin/sh
# validation/tracking_backend_consistency.jl on the tree in the current directory, the GPU legs required, at its
# default point (N = point); $1 = output file.
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-UF
{
  echo "# OCTOPUS_REQUIRE_GPU_CONTRACT=1 jl-UF --project=. --threads=4 validation/tracking_backend_consistency.jl  (cwd $(pwd))"
  start=$(date +%s)
  OCTOPUS_REQUIRE_GPU_CONTRACT=1 $J --project=. --threads=4 validation/tracking_backend_consistency.jl 2>&1 | grep -v "CUDA_Runtime_jll\|unsupported combination\|^\[0K\|Warning: CUDA\|^[│┌└]"
  echo "# exit status of the pipeline's julia: see above; wall time $(( $(date +%s) - start )) s"
} > "$1"
