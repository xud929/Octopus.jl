# rv3_wide_rows.jl (reviewer RV3, 2026-12-13): the wide Float64 strong beam (unit F7's finding 2; unit W's documented
# limit and its beyond row, eta 0.3) read by the rounding reader (`_rounding_read`, CPU arm, N = 2000, 3 turns, the
# element-boundary scale, witness=true so envX runs on every declared coordinate) under two w(z): the tree's, and the
# 256-bit w correctly rounded to Float64 (an `@eval` of the Float64 `faddeeva_w_approx_reim`, this process only; the
# 256-bit reference never calls the Float64 function). Per beam: the worst ratio d / (C_A(P) max(envX, 1)) over turns
# and coordinates, its coordinate, and the worst px / py in ulps of scale. What the documented limit's B is made of: the
# difference's amplification of w's own error (W's words), and how much of it a correctly rounded w removes.
# Usage: julia --project=. --threads=4 rv3_wide_rows.jl [eta ...]
using Octopus, Printf, Logging
const O = Octopus
wide(eta; s=1.0e-3, kbb=1.0e-4) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=kbb, beta=(1.0, 1.0),
                                                       sigma=(s * sqrt((1 + eta) / (1 - eta)), s)))
# ARGS: etas to read at kbb 1e-4 (default 0.05, 0.1, 0.3, 0.5, 0.8 and 0.3 at kbb 1e-6)
rows = isempty(ARGS) ? vcat([(eta, 1.0e-4) for eta in (0.05, 0.1, 0.3, 0.5, 0.8)], [(0.3, 1.0e-6)]) :
       [(parse(Float64, a), 1.0e-4) for a in ARGS]
function readall(tag)
    out = Dict{Any,Any}()
    for (eta, kbb) in rows
        el = O._cross_backend_in_precision(wide(eta; kbb=kbb), Float64)
        r = with_logger(NullLogger()) do
            O._rounding_read("wide eta $(eta) kbb $(kbb)", el, Float64; turns=3, arms=:cpu, n=2000, witness=true)
        end
        wr = 0.0; wc = :none; pp = 0.0
        for x in r.rows
            q = isnan(x.d_cpu) ? 0.0 : x.d_cpu
            ratio = q / (x.C_A * max(isnan(x.envX) ? 1.0 : x.envX, 1.0))
            ratio > wr && (wr = ratio; wc = x.c)
            x.c in (:px, :py) && (pp = max(pp, q))
        end
        out[(eta, kbb)] = (wr, wc, pp)
        @printf("  %-22s eta %-5g kbb %-7g sigma 1 mm: worst ratio %7.3f (%s), worst px/py %9.1f ulps of scale, declared %s, violations %d\n",
                tag, eta, kbb, wr, wc, pp, r.declared !== nothing, length(r.violations))
        flush(stdout)
    end
    out
end
println("# tree ", (try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "(an exported tree at " * pkgdir(Octopus) * ")" end))
a = readall("tree")
@eval O @inline function faddeeva_w_approx_reim(zr::Float64, zi::Float64)
    w = setprecision(BigFloat, 256) do
        faddeeva_w(Complex{BigFloat}(BigFloat(zr), BigFloat(zi)))
    end
    return Float64(real(w)), Float64(imag(w))
end
b = Base.invokelatest(readall, "w correctly rounded")
println("summary, worst ratio of C_A max(envX, 1) (its coordinate): tree | w correctly rounded")
for k in rows
    @printf("  eta %-5g kbb %-7g %7.3f (%s) | %7.3f (%s)\n", k[1], k[2], a[k][1], a[k][2], b[k][1], b[k][2])
end
