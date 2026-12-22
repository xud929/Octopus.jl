#!/bin/bash
set -eu
export CUDA_VISIBLE_DEVICES=
export JULIA_DEPOT_PATH="$D/hidden-depot:$HOME/.julia:"
target="reference_preparation,artifact_observers,turn_modulation,beam_reference,ptc_elements,strong_beam_scales,elements_tracking,lattice_machine,large_lattice_execution,task_selection,contracts_metadata,rounding_float32,rounding_float64,mpi,strong_strong,cuda,beam_core,examples_validation"
export FILES="$target"
date
taskset -c 36-63,100-127 julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["parallel=11","only="*ENV["FILES"]], julia_args=["--threads=4"])'
date
