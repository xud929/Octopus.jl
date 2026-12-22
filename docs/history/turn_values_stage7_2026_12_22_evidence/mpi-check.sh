#!/bin/bash
set -eu
export CUDA_VISIBLE_DEVICES=
export JULIA_DEPOT_PATH="$D/mpi-check-depot:$HOME/.julia:"
target="mpi,task_selection,strong_strong,reference_preparation"
export FILES="$target"
date
taskset -c 36-63,100-127 julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["parallel=11","only="*ENV["FILES"]], julia_args=["--threads=4"])'
date
