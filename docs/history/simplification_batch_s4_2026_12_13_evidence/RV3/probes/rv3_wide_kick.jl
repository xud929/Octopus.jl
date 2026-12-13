# rv3_wide_kick.jl (reviewer RV3, 2026-12-13): where the wide Float64 strong beam's digits go (unit F7's finding 2, unit W's
# item 4). The Float64 elliptical kick `gaussian_beambeam_kick(s1, s2, x, y)` (s = 1 natural units: s1 = sqrt(1 + eta),
# s2 = sqrt(1 - eta)) against its 256-bit value at field points of normalized radius rho (rho^2 = x^2/s1^2 + y^2/s2^2)
# from 1e-3 to 1 on 7 angles: (1) the kick's absolute error in units of eps (the natural scale 1/s = 1), its error
# relative to the kick at the same point, and to the kick at rho = 0.1 (the reader's metric for a beam whose particles
# reach rho 0.1: ulps of the largest |K| over the beam), the route (`_use_elliptic_near_axis`: the radial series or the
# Faddeeva difference); (2) at the Faddeeva route, the share of each term: A |w(z1) - w1_exact| and A B |w(z2) -
# w2_exact| in eps, against the total; (3) the same kick with w correctly rounded (`@eval` of the Float64
# `faddeeva_w_approx_reim` returning the 256-bit w rounded; this process only). Usage: julia --project=. rv3_wide_kick.jl
using Octopus, Printf
const O = Octopus
setprecision(BigFloat, 256)
etas = (0.01, 0.05, 0.2, 0.8)
rhos = 10.0 .^ (-3:0.5:0)
angs = (0.0, 0.25, 0.5, 0.785, 1.0, 1.3, pi / 2)
function readk(tag)
    out = Dict{Tuple{Float64,Float64},Tuple{Float64,Float64,Float64}}()
    for eta in etas
        s1, s2 = sqrt(1 + eta), sqrt(1 - eta)
        Kref = maximum(abs(complex(O.gaussian_beambeam_kick(BigFloat(s1), BigFloat(s2), BigFloat(0.1 * s1 * cos(t)), BigFloat(0.1 * s2 * sin(t)))...)) for t in angs)
        for rho in rhos
            worst_abs = 0.0; worst_rel = 0.0; route = ""; wa1 = 0.0; wa2 = 0.0
            for t in angs
                x, y = rho * s1 * cos(t), rho * s2 * sin(t)
                K = O.gaussian_beambeam_kick(s1, s2, x, y)
                KE = O.gaussian_beambeam_kick(BigFloat(s1), BigFloat(s2), BigFloat(x), BigFloat(y))
                e = Float64(abs(complex(BigFloat(K[1]) - KE[1], BigFloat(K[2]) - KE[2])))
                worst_abs = max(worst_abs, e / eps())
                worst_rel = max(worst_rel, e / Float64(abs(complex(KE...))) / eps())
                near = O._use_elliptic_near_axis(s1, s2, abs(x), abs(y), (s1^2 - s2^2) / (s1^2 + s2^2))
                route = near ? "series" : "faddeeva"
                if !near
                    den = sqrt(2 * (s1^2 - s2^2)); A = 2 * sqrt(pi) / den
                    B = exp(-x^2 / (2s1^2) - y^2 / (2s2^2))
                    z1 = complex(abs(x) / den, abs(y) / den); z2 = complex(s2 / s1 * abs(x) / den, s1 / s2 * abs(y) / den)
                    w1 = faddeeva_w(z1); w2 = faddeeva_w(z2)
                    w1e = O.faddeeva_w(Complex{BigFloat}(z1)); w2e = O.faddeeva_w(Complex{BigFloat}(z2))
                    wa1 = max(wa1, A * Float64(abs(w1 - w1e)) / eps()); wa2 = max(wa2, A * B * Float64(abs(w2 - w2e)) / eps())
                end
            end
            out[(eta, rho)] = (worst_abs, worst_rel, worst_abs * eps() / Float64(Kref) / eps())
            @printf("  %-22s eta %-5g rho %-8.3g %-8s |dK| %8.2f eps (natural scale)  rel %10.2f eps  in ulps of max|K(rho 0.1)| %8.2f   A|dw1| %7.2f  A B|dw2| %7.2f eps\n",
                    tag, eta, rho, route, worst_abs, worst_rel, worst_abs * eps() / Float64(Kref) / eps(), wa1, wa2)
        end
    end
    return out
end
println("(1, 2) the tree's Float64 kick against the 256-bit kick")
a = readk("tree")
@eval O @inline function faddeeva_w_approx_reim(zr::Float64, zi::Float64)
    w = setprecision(BigFloat, 256) do
        faddeeva_w(Complex{BigFloat}(BigFloat(zr), BigFloat(zi)))
    end
    return Float64(real(w)), Float64(imag(w))
end
println("(3) the same kick with w correctly rounded")
b = Base.invokelatest(readk, "w correctly rounded")
