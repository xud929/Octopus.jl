# rv3_near_round_with.jl (reviewer RV3, 2026-12-13): validation/near_round_gaussian_transition.jl run after a prelude
# (an `@eval` of a candidate method, this process only; after RV2's rv2_near_round_cf_plus1.jl), to read what the
# calibration measures: the observed conditioning factors, the outer response errors, the force errors.
# Usage: julia --project=. --threads=4 rv3_near_round_with.jl <prelude.jl or none> <path to the validation script>
using Octopus
ARGS[1] == "none" || (include(ARGS[1]); println("prelude: ", ARGS[1]))
# the script's main block runs under `if abspath(PROGRAM_FILE) == @__FILE__`: its text is read with that guard set true
src = replace(read(ARGS[2], String), "if abspath(PROGRAM_FILE) == @__FILE__" => "if true")
Base.invokelatest(include_string, Main, src, ARGS[2])
