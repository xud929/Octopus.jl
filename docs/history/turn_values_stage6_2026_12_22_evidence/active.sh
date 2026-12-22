#!/bin/bash
# Follow the selected CPU-only suite with the device and both mask tests.
set -eu
mapfile -t primary < <(sed -n 's/^@testset "\(Programmed ring.*\)" begin$/\1/p' test/suite/{reference_preparation,artifact_observers}.jl)
mapfile -t entrance < <(sed -n 's/^@testset "\(Reference preparation: the ramp.s entrance check.*\)" begin$/\1/p' test/suite/reference_preparation.jl)
julia --project=. --threads=4 --startup-file=no --check-bounds=yes test/run_extracted_testsets.jl \
    "${primary[@]}" "${entrance[@]}" \
    "A programmed boundary checks the ratio in coordinate precision before tracking" \
    "No method grows a Core.Box outside the argued allowlist" \
    "CUDA last_luminosity is the final turn's value, as on CPU" \
    "A CUDA placement checks the first nonempty beam and each loss mask before actions" \
    "Longitudinal conventions convert exactly" \
    "RF velocity slip closes the full slip factor (F16)" \
    "Cavity chain composition, single-pass refusal, harmon resolution" \
    "Accelerating cavity changes the reference exactly (Scope B)" \
    "A moving single-pass gain binds the next cavity and the recorded exit"
