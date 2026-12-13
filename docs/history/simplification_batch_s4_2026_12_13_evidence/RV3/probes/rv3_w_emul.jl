# rv3_w_emul.jl (reviewer RV3, 2026-12-13): a prelude emulating unit W's two tracking changes on the base before they
# landed (read from W's working tree at 02:20: Johnson's term count nu + 1, the Float64 near-round factor 8 with
# BigFloat's derived from it), this process only; each reading is re-checked on W's commit when it lands.
include(joinpath(@__DIR__, "rv3_cf_plus1.jl"))
@eval Octopus @inline _near_round_conditioning_factor(::Type{Float64}) = 8.0
@eval Octopus _near_round_conditioning_factor(::Type{BigFloat}) = BigFloat(8)
