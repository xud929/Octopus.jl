#!/bin/bash
set -eu
mapfile -t titles < <(sed -n 's/^@testset "\(Programmed ring.*\)" begin$/\1/p' test/suite/reference_preparation.jl)
printf '%s\n' "${titles[@]}"
julia --project=. --threads=4 --startup-file=no test/run_extracted_testsets.jl "${titles[@]}"
