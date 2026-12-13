# w_r0_rows.jl (unit W, 2026-12-13; lead RV3-1): the reader (`_rounding_read`, N 2000, 3 turns, CPU arm) on wide strong
# beams inside the near-round range (1 and 2 mm, kbb 1e-4, eta 0.005 to 0.05) and on the set's worst near-round row, with
# the Float64 w's Maclaurin series taken out to radius r0 = 0.5 (the tree), 0.75 and 1.0 (an `@eval` of the generic
# `faddeeva_w_upper_reim` in this process only, the series w_origin.jl measured at each r0's term count): the worst
# coordinate, its ulps and its ratio d / (C_A max(envX, 1)), and py's ulps against the near-round bound 1024.
# Usage: run_logged.sh <log> --threads=4 w_r0_rows.jl
using Octopus, Printf, Logging
const O = Octopus
include(joinpath(@__DIR__, "w_origin_kernels.jl"))
nr(eta, s, kbb) = O._cross_backend_in_precision(GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=kbb,
    beta=(1.0, 1.0), sigma=(s * sqrt((1 + eta) / (1 - eta)), s))), Float64)
rows = vcat([("$(s * 1e3) mm eta $(eta) kbb 1e-4", nr(eta, s, 1.0e-4)) for s in (1.0e-3, 2.0e-3) for eta in (0.005, 0.01, 0.02, 0.05)],
            [("100 um eta 0.01 (1 + 1e-6), the set's worst near-round row", nr(0.01 * (1 + 1.0e-6), 1.0e-4, 1.0e-8)),
             ("100 um eta 0.02 (an added row)", nr(0.02, 1.0e-4, 1.0e-8))])
function readall(tag)
    for (label, el) in rows
        r = with_logger(NullLogger()) do
            O._rounding_read(label, el, Float64; turns=3, arms=:cpu, n=2000)
        end
        worst = (0.0, :none, 0.0); py = 0.0
        for row in r.rows
            v = isnan(row.d_cpu) ? 0.0 : row.d_cpu
            ratio = v / (row.C_A * max(isnan(row.envX) ? 1.0 : row.envX, 1.0))
            ratio > worst[1] && (worst = (ratio, row.c, v))
            row.c in (:px, :py) && (py = max(py, v))
        end
        @printf("  %-8s %-58s worst %s %.4g ulps (ratio %.3f); px/py %.4g ulps (bound 1024)\n", tag, label, worst[2], worst[3], worst[1], py)
        flush(stdout)
    end
end
readall("r0 0.5")
for (r0, N) in ((0.75, 33), (1.0, 39))
    c = O._faddeeva_series_coefficients(N)
    @eval O @inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
        x = abs(zr); y = zi
        if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
            return _faddeeva_w_cf_reim(zr, y)
        end
        fma(x, x, y * y) < $(r0^2) && return Main.onepu(zr, zi, $c)
        return Main.weideman(zr, zi)
    end
    Base.invokelatest(readall, "r0 $(r0)")
end
