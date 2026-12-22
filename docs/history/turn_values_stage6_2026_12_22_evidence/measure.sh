#!/bin/bash
set -eu
export JULIA_DEPOT_PATH="$D/mpi-clock-depot:$D/test-depot:$HOME/.julia:"
export CUDA_VISIBLE_DEVICES=
bash "$D/load.sh" > "$D/mpi-load.txt"
numactl --physcpubind=4-7 --membind=0 julia --startup-file=no --check-bounds=yes --threads=4 --project="$D/test-env" "$D/mpi_measure.jl" "$D"
bash "$D/load.sh" >> "$D/mpi-load.txt"
