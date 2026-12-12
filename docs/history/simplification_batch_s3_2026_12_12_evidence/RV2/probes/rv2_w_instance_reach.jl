# rv2_w_instance_reach.jl (reviewer RV2, 2026-12-12): which |z| the instance set's near-round rows hand w(z), and whether
# the `@eval` of rv2_w_nearround_rows.jl reaches the kick. (1) The reader's beam (`_contract_default_initial_rep(2000,
# Float64)`) against the near-round strong beam (100 um, eta as named): the largest |x| / sigma_x, |y| / sigma_y and the
# largest |z1|, |z2| the elliptic kick forms. (2) The tree's w at (46.32, 44.73) and the kick at a particle there, before
# and after the probe's nu + 1 `@eval`, called through `invokelatest`.
using Octopus, Printf
const O = Octopus
base = O._contract_default_initial_rep(2000, Float64)
x, y = base.x, base.y
@printf("the reader's beam, 2000 particles: max |x| %.3g m, max |y| %.3g m, rms x %.3g, rms y %.3g\n",
        maximum(abs, x), maximum(abs, y), sqrt(sum(abs2, x) / length(x)), sqrt(sum(abs2, y) / length(y)))
for eta in (5.0e-4, 1.0e-3, 2.0e-3, 5.0e-3, 0.01, 0.02, 0.05)
    s1 = 100.0e-6 * sqrt((1 + eta) / (1 - eta)); s2 = 100.0e-6
    den = sqrt(2) * sqrt(s1^2 - s2^2)
    z1 = maximum(hypot(abs(a) / den, abs(b) / den) for (a, b) in zip(x, y))
    z2 = maximum(hypot(s2 / s1 * abs(a) / den, s1 / s2 * abs(b) / den) for (a, b) in zip(x, y))
    @printf("  eta %-7g max |x|/sig1 %6.3f, |y|/sig2 %6.3f; max |z1| %8.2f, |z2| %8.2f (the fraction's 23-eps zone: 20 to 160)\n",
            eta, maximum(abs, x) / s1, maximum(abs, y) / s2, z1, z2)
end
pt = (46.32, 44.73)
before = O.faddeeva_w_upper_reim(pt...)
kb = gaussian_beambeam_kick(1.0e-4 * sqrt(1.001 / 0.999), 1.0e-4, 3.0e-4, 2.0e-4)
include(joinpath(@__DIR__, "rv2_cf_plus1.jl"))
after = Base.invokelatest(O.faddeeva_w_upper_reim, pt...)
ka = Base.invokelatest(gaussian_beambeam_kick, 1.0e-4 * sqrt(1.001 / 0.999), 1.0e-4, 3.0e-4, 2.0e-4)
setprecision(BigFloat, 256)
ex = O.faddeeva_w(Complex{BigFloat}(BigFloat(pt[1]), BigFloat(pt[2])))
e(w) = Float64(abs(Complex{BigFloat}(BigFloat(w[1]), BigFloat(w[2])) - ex) / abs(ex) / eps())
@printf("w(46.32, 44.73): tree %.3f eps, after the eval %.3f eps; a kick at (3, 2) sigma, eta 0.001: %s -> %s\n", e(before), e(after), kb, ka)
