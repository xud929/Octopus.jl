#!/bin/sh
# Run UF's testset extracted, on the tree in the current directory; $1 = output file, $2 = header note.
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-UF
export JULIA_LOAD_PATH="@:/tmp/claude-octopus-sb1/UF/fdenv:@stdlib"
T="The pole faces and the hard-edge dipole fringe read b0 + kn[1], PTC's total bn(1): the :exact and :drift_kick twins agree to their integration, a dual b0 of value 0 reads the Float64 element (the simplification batch's unit UF)"
{
  echo "# JULIA_LOAD_PATH=@:<fdenv>:@stdlib jl-UF --project=. --threads=4 test/run_extracted_testsets.jl '<UF title>' -- $2"
  $J --project=. --threads=4 test/run_extracted_testsets.jl "$T" 2>&1 | grep -v "CUDA_Runtime_jll\|unsupported combination\|^\[0K\|Warning: CUDA\|^[│┌└]\|Precompil\|✓\|dependenc"
} > "$1"
