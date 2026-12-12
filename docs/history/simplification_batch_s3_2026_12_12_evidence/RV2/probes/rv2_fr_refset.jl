# rv2_fr_refset.jl (reviewer RV2, 2026-12-12): rv2_fr_steps.jl's case L variant (8 cells, order 4, Float32) with the
# 256-bit reference integrating the Float32 arm's own Forest-Ruth set (d1 = BigFloat(Float32(_FR_D1)), d2 = 1/2 - d1,
# k1 = BigFloat(Float32(_FR_K1)), k2 = 1 - 2 k1; unit U5's "reference with the T-rounded set", u5_fr_need_k.jl), an
# `@eval` of the BigFloat helper in this process only, so the distance is the arm's arithmetic alone and not the
# coefficients' values. Quadrupole lengths 0.5 (case L's) and 0.2, nst 1 and 4. Compare with rv2_fr_steps*.out's tree rows.
# Usage: julia --project=. --threads=4 rv2_fr_refset.jl
using Octopus, Printf, Logging
const O = Octopus
include(joinpath(@__DIR__, "rv2_fr_steps_lib.jl"))
@eval O @inline function _forest_ruth_coefficients(::Type{BigFloat})
    d1 = BigFloat(Float32(_FR_D1)); k1 = BigFloat(Float32(_FR_K1))
    return (d1, one(BigFloat) / 2 - d1, k1, one(BigFloat) - 2 * k1)
end
for (Lq, nst) in ((0.5, 1), (0.2, 1), (0.2, 4))
    Base.invokelatest(read_variant, "reference with the Float32 set", Lq, nst)
end
