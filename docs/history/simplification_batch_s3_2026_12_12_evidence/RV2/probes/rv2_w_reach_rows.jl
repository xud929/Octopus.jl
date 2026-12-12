# rv2_w_reach_rows.jl (reviewer RV2, 2026-12-12): the instance set's near-round strong beams (100 um, the rows'
# `near_round(eta)`) hold the reader's beam within 1 sigma (rv2_w_instance_reach.out); here the same beams at sigma
# 100 um and at 100/6 um (the reader's beam then reaches about 6 sigma), Float64, read by the rounding reader on the
# CPU arm (`_rounding_read`, N = 2000, 3 turns, the element-boundary scale), the worst of px and py over the turns in
# ulps of the scale, under three w(z): the tree's; Johnson's fraction with one more term (rv2_cf_plus1.jl); the 256-bit
# w rounded to Float64 (a correctly rounded w, the floor a Float64 w can reach). Each `@eval` in this process only;
# the 256-bit reference never calls the Float64 function.
# Usage: julia --project=. --threads=4 rv2_w_reach_rows.jl
using Octopus, Printf, Logging
const O = Octopus
nr(eta, s) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
                                      sigma=(s * sqrt((1 + eta) / (1 - eta)), s)))
rows = [(eta, s) for s in (100.0e-6, 100.0e-6 / 6) for eta in (1.0e-3, 5.0e-3, 0.02, 0.05, 0.2, 0.5)]
function readall(tag)
    out = Dict{Tuple{Float64,Float64},Float64}()
    for (eta, s) in rows
        el = O._cross_backend_in_precision(nr(eta, s), Float64)
        r = with_logger(NullLogger()) do
            O._rounding_read("near round eta $(eta), sigma $(s)", el, Float64; turns=3, arms=:cpu, n=2000)
        end
        w = maximum(x.d_cpu for x in r.rows if x.c in (:px, :py))
        out[(eta, s)] = w
        @printf("  %-22s eta %-6g sigma %-9.3g verified %-5s declared %-5s worst px/py %8.2f ulps of scale\n",
                tag, eta, s, r.verified, r.declared !== nothing, w)
        flush(stdout)
    end
    out
end
a = readall("tree")
include(joinpath(@__DIR__, "rv2_cf_plus1.jl"))
b = Base.invokelatest(readall, "fraction nu + 1")
@eval O @inline function faddeeva_w_approx_reim(zr::Float64, zi::Float64)
    w = setprecision(BigFloat, 256) do
        faddeeva_w(Complex{BigFloat}(BigFloat(zr), BigFloat(zi)))
    end
    return Float64(real(w)), Float64(imag(w))
end
c = Base.invokelatest(readall, "w correctly rounded")
println("summary, worst px/py over 3 turns in ulps of scale: tree | nu + 1 | correctly rounded")
for k in rows
    @printf("  eta %-6g sigma %-9.3g %8.2f | %8.2f | %8.2f\n", k[1], k[2], a[k], b[k], c[k])
end
