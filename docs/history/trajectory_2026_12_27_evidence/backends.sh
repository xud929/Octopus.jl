#!/bin/bash
# Run from the root with a fresh output directory and an idle CUDA device.
set -eu
out=$1
mkdir "$out"
export JULIA_DEPOT_PATH="$out/depot:$HOME/.julia:"
export OCTOPUS_REQUIRE_GPU_CONTRACT=1
for script in validation/*backend_consistency.jl; do
    log="$out/$(basename "$script").log"
    rc=0
    {
        echo "$script"
        date -Is
        julia --version
        nvidia-smi --query-gpu=name,driver_version --format=csv
        julia --project=. --threads=4 --startup-file=no "$script" || rc=$?
        echo "exit $rc"
        date -Is
    } > "$log" 2>&1
    tail -n 4 "$log"
    test "$rc" -eq 0 || exit "$rc"
done
