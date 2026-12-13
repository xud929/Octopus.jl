# near_round_factor.jl (unit W, the rounding simplification batch's fourth session, 2026-12-13; leads RV2-1, RV2-3):
# validation/near_round_gaussian_transition.jl run with the Float64 near-round conditioning factor set to W_FACTOR64
# (an `@eval` of `_near_round_conditioning_factor(::Type{Float64})` in this process only, before the script's main
# block: the CPU evaluators and the CUDA parity kernel recompile in the newest world; unset: the tree's factor), to
# read the observed outer conditioning factor, the errors and the continuity gaps at each candidate's edge
# eta_* = (8 C eps / 3)^(1/4). Usage: W_FACTOR64=4 run_logged.sh <log> --threads=4 near_round_factor.jl
# <path to validation/near_round_gaussian_transition.jl>
using Octopus
f = get(ENV, "W_FACTOR64", "")
if !isempty(f)
    c = parse(Float64, f)
    @eval Octopus @inline _near_round_conditioning_factor(::Type{Float64}) = $c
end
println("Float64 near-round conditioning factor in this process: ", Octopus._near_round_conditioning_factor(Float64),
        isempty(f) ? " (the tree's)" : " (W_FACTOR64)")
# the script's main block runs under `if abspath(PROGRAM_FILE) == @__FILE__`: its text is read with that guard set true
src = replace(read(ARGS[1], String), "if abspath(PROGRAM_FILE) == @__FILE__" => "if true")
Base.invokelatest(include_string, Main, src, ARGS[1])
