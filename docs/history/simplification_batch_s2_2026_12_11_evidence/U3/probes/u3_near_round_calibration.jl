# Unit U3 (2026-12-11), PROBE ONLY: the near-round switch's calibration under the new w(z).
# validation/near_round_gaussian_transition.jl gates observed/nominal outer conditioning factor in [0.4, 2.5]; with the
# Float64-accurate w (Float32 evaluated in Float64) Float32 reads 2.945 against the nominal 8 (0.368; 4.95 on the base,
# 0.62) and Float64 40.5 against 64 (0.63; 61.94 on the base). This probe re-runs the script's sweep for each type with
# the nominal factor as src/ has it and halved (Float32 8 and 4, Float64 64 and 32, @eval'd; the factor sizes the
# switch's outer edge (8/3 C eps)^(1/4)), and prints the observed factor, the force and response errors and the
# endpoint continuity, so the choice (keep the factor and widen the band, or recalibrate) is made on numbers. It changes
# nothing in src/.
# Run: numactl --cpunodebind=0 --membind=0 jl-U3 --project=. --threads=4 u3_near_round_calibration.jl
include(joinpath(@__DIR__, "..", "..", "..", "..", "..", "validation", "near_round_gaussian_transition.jl"))
const O = Octopus
for (T, Cs) in ((Float32, (8.0f0, 4.0f0)), (Float64, (64.0, 32.0)))
    for C in Cs
        @eval O @inline _near_round_conditioning_factor(::Type{$T}) = $C
        r = Base.invokelatest(run_near_round_transition_validation, T)
        println(T, " nominal ", C, ": observed ", r.observed_outer_conditioning_factor, " (ratio ",
                Float64(r.observed_outer_conditioning_factor) / Float64(C), "), eta interval ", (r.eta_inner, r.eta_outer),
                ", max force rel ", r.max_force_relative_error, ", max response rel ", r.max_response_relative_error,
                ", outer continuity ", r.outer_continuity)
    end
end
