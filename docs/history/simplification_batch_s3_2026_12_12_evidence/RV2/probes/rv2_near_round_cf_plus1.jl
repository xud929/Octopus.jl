# rv2_near_round_cf_plus1.jl (reviewer RV2, 2026-12-12): validation/near_round_gaussian_transition.jl run with
# Johnson's continued fraction given one more term (rv2_cf_plus1.jl, an `@eval` in this process only), to read what
# RV2-1's direction would move in the near-round calibration (the observed conditioning factors, the force errors, the
# CUDA parity: the device kernel recompiles with the redefined method). Usage: julia --project=. --threads=4
# rv2_near_round_cf_plus1.jl <path to validation/near_round_gaussian_transition.jl>
using Octopus
include(joinpath(@__DIR__, "rv2_cf_plus1.jl"))
println("faddeeva fraction: nu + 1 (rv2_cf_plus1.jl)")
# the script's main block runs under `if abspath(PROGRAM_FILE) == @__FILE__`: its text is read with that guard set true
src = replace(read(ARGS[1], String), "if abspath(PROGRAM_FILE) == @__FILE__" => "if true")
Base.invokelatest(include_string, Main, src, ARGS[1])
