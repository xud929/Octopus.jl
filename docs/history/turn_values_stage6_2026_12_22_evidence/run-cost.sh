#!/bin/bash
set -eu
# D contains these files and the stage 5 timing harness, which includes
# profiling/turn_value_refresh.jl from the current checkout.
export JULIA_DEPOT_PATH="$D/clock-depot:$HOME/.julia:"
numactl --physcpubind=4-7 --membind=0 julia --startup-file=no --project=. --threads=4 -e 'using Octopus'
bash "$O5/cost.sh"
