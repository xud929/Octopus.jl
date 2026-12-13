# rv3_factor8_rounded.jl (reviewer RV3, 2026-12-13): a prelude: the Float64 near-round conditioning factor 8 (unit W's
# value) and the host's Float64 w correctly rounded (rv3_w_rounded.jl), this process only, so the validation's observed
# factor at factor 8's edge is read on a w with no error but its final rounding.
include(joinpath(@__DIR__, "rv3_w_rounded.jl"))
@eval Octopus @inline _near_round_conditioning_factor(::Type{Float64}) = 8.0
