# rv3_s_edges.jl (reviewer RV3, 2026-12-13): unit S's small edges (RV2-13 (a), the reader's number printing, the
# near-round moments' series in BigFloat): w at non-finite arguments in both precisions and both routes
# (`faddeeva_w_upper_reim`, `faddeeva_w`), `_rounding_fmt` on a few values, and `_near_round_moments_0_6` at 256 bits
# against the same at 512 bits for q <= 2 (the series' truncation, small observation (6)).
# Usage: julia --project=. rv3_s_edges.jl
using Octopus, Printf
const O = Octopus
println("# tree ", (try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "(an exported tree at " * pkgdir(Octopus) * ")" end))
for T in (Float64, Float32), (x, y) in ((Inf, Inf), (Inf, 1.0), (1.0, Inf), (-Inf, Inf), (Inf, 0.0), (NaN, 1.0), (1.0e300, 1.0e300))
    a = O.faddeeva_w_upper_reim(T(x), T(y))
    b = O.faddeeva_w(complex(T(x), T(y)))
    @printf("  %-7s w(%g, %g): upper_reim (%s, %s), faddeeva_w %s\n", T, x, y, repr(a[1]), repr(a[2]), repr(b))
end
for v in (1.2999999999999999e-73, 0.1 + 0.2, 1024.0, 3.0e-5, 12345.678, 0.0, NaN, Inf)
    @printf("  _rounding_fmt(%s) = %s\n", repr(v), O._rounding_fmt(v))
end
worst = 0.0
for q in range(0.001, 2.0; length=200)
    a = setprecision(BigFloat, 256) do
        O._near_round_moments_0_6(BigFloat(q))
    end
    b = setprecision(BigFloat, 512) do
        O._near_round_moments_0_6(BigFloat(q))
    end
    for k in eachindex(a)
        r = abs(b[k]) > 0 ? Float64(abs(a[k] - b[k]) / abs(b[k])) : Float64(abs(a[k] - b[k]))
        global worst = max(worst, r)
    end
end
@printf("  _near_round_moments_0_6 at 256 against 512 bits, q in [0.001, 2]: worst relative %.3g (2^%.1f)\n", worst, log2(max(worst, 1e-300)))
