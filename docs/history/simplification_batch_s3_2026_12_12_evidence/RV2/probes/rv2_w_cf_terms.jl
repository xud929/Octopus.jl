# rv2_w_cf_terms.jl (reviewer RV2, 2026-12-12): the continued fraction's zone of rv2_w_cf_region.jl, |z| in [20, 160),
# 91 angles x 49 radii: the tree's `faddeeva_w_upper_reim` (Johnson's term count nu), the host's function before unit U3
# (SpecialFunctions' `erfcx(-im z)`, which computes Johnson's w in the Faddeeva package), and the same fraction with
# nu + 1, nu + 2, nu + 4 terms (a copy of `_faddeeva_w_cf_reim`'s loop, here only), each against the 256-bit w, in eps.
# Usage: julia --project=. rv2_w_cf_terms.jl
using Octopus, Printf
using SpecialFunctions: erfcx
setprecision(BigFloat, 256)
const O = Octopus
wex(x, y) = O.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
function cf_extra(x::Float64, y::Float64, extra::Int)
    ispi = O.FADDEEVA_WEIDEMAN_INVSQRTPI
    nu = floor(3.9 + 11.398 / (0.08254 * x + 0.1421 * y + 0.2023)) + extra
    wr, wi = x, y
    nu = 0.5 * (nu - 1)
    while nu > 0.4
        invden = nu / (wr * wr + wi * wi)
        wr, wi = x - wr * invden, y + wi * invden
        nu -= 0.5
    end
    invden = ispi / (wr * wr + wi * wi)
    return invden * wi, invden * wr
end
err(w::Tuple, e) = Float64(abs(Complex{BigFloat}(BigFloat(w[1]), BigFloat(w[2])) - e) / abs(e) / eps())
names = ("tree (nu)", "erfcx (base host)", "nu + 1", "nu + 2", "nu + 4")
worst = zeros(length(names)); at = fill((0.0, 0.0), length(names))
cost = zeros(length(names))
for r in 10.0 .^ range(log10(20.0), log10(160.0); length=49), t in range(0.0, pi / 2; length=91)
    x, y = r * cos(t), r * sin(t)
    (y > 7 || (x > 6 && (y > 1 || (x > 8 && y > 1e-10) || x > 28))) || continue
    e = wex(x, y)
    vals = (O.faddeeva_w_upper_reim(x, y), reim(erfcx(-im * complex(x, y))), cf_extra(x, y, 1), cf_extra(x, y, 2), cf_extra(x, y, 4))
    for k in eachindex(vals)
        v = err(vals[k], e)
        v > worst[k] && (worst[k] = v; at[k] = (x, y))
    end
end
println("|z| in [20, 160), 49 radii x 91 angles, the continued fraction's zone; worst |w - w_exact| / |w_exact| in eps(Float64)")
for k in eachindex(names)
    @printf("  %-20s %7.2f eps at (%.4g, %.4g)\n", names[k], worst[k], at[k]...)
end
# the cost of the extra terms, where the strong beam's near-round arguments land (|z| ~ 20 .. 160): ns per call
xs = [r * cos(t) for r in range(20.0, 160.0; length=64) for t in range(0.2, 1.3; length=16)]
ys = [r * sin(t) for r in range(20.0, 160.0; length=64) for t in range(0.2, 1.3; length=16)]
function bench(f, xs, ys)
    s = 0.0
    t = @elapsed for _ in 1:200, i in eachindex(xs)
        a, b = f(xs[i], ys[i]); s += a + b
    end
    return t / (200 * length(xs)) * 1e9, s
end
for (name, f) in (("tree", (x, y) -> O.faddeeva_w_upper_reim(x, y)), ("nu + 2", (x, y) -> cf_extra(x, y, 2)), ("nu + 4", (x, y) -> cf_extra(x, y, 4)))
    bench(f, xs, ys)
    @printf("  cost %-8s %6.1f ns per call (|z| in [20, 160], host, one thread)\n", name, bench(f, xs, ys)[1])
end
