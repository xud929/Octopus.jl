# Unit U3 (2026-12-11), PROBE ONLY: Johnson's continued fraction near the edges of its region, where src/ hands over
# from Weideman's form (y > 7, or x > 6 with y > 0.1, or x > 8 with y > 1e-10, or x > 28), Float64, against the 256-bit
# w: (a) the CF as src/ runs it (`_faddeeva_w_cf_reim`), (b) Weideman's N = 40 form evaluated there instead (the same
# body as src/ without the CF branch), on dense scans of each edge: x in [6, 12] by 0.005 at y = 0.1 (just above),
# 0.15, 0.2, 0.3, 0.5, 1, 2, 4, 6.99; y in [7, 9] by 0.005 at x = 0, 1, 2, 4, 6, 8; x in [8, 12] by 0.01 at
# y = 1e-10 (just above), 1e-8, 1e-4, 0.01, 0.05; and x in [28, 40] by 0.01 at y = 0.
# Run: numactl --cpunodebind=0 --membind=0 jl-U3 --project=. --threads=1 u3_cf_edge.jl
using Octopus, Printf
const O = Octopus
setprecision(BigFloat, 256)
@inline function weideman_only(zr::T, zi::T) where {T}
    L = T(O.FADDEEVA_WEIDEMAN_L)
    denr = L + zi; deni = -zr
    zrZ, ziZ = O._cdiv_reim(L - zi, zr, denr, deni)
    pr = zero(T); pim = zero(T)
    for c in O.FADDEEVA_WEIDEMAN_COEFFS
        pr, pim = fma(pr, zrZ, fma(-pim, ziZ, T(c))), fma(pr, ziZ, pim * zrZ)
    end
    den2r, den2i = O._cmul_reim(denr, deni, denr, deni)
    tr, ti = O._cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
    ir, ii = O._cdiv_reim(T(O.FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
    return tr + ir, ti + ii
end
sets = [("x in [6,12], y = $(y)", [(x, y) for x in 6.0:0.005:12.0]) for y in (0.1 + 1e-12, 0.15, 0.2, 0.3, 0.5, 1.0, 2.0, 4.0, 6.99)]
append!(sets, [("y in [7,9], x = $(x)", [(x, y) for y in (7.0 + 1e-12):0.005:9.0]) for x in (0.0, 1.0, 2.0, 4.0, 6.0, 8.0)])
append!(sets, [("x in [8,12], y = $(y)", [(x, y) for x in 8.0:0.01:12.0]) for y in (1.0e-10 * (1 + 1e-6), 1.0e-8, 1.0e-4, 0.01, 0.05)])
push!(sets, ("x in [28,40], y = 0", [(x, 0.0) for x in 28.01:0.01:40.0]))
for (label, pts) in sets
    wc = 0.0; zc = (0.0, 0.0); ww = 0.0; zw = (0.0, 0.0)
    for (x, y) in pts
        ref = faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
        e(w) = Float64(abs(Complex{BigFloat}(BigFloat(w[1]), BigFloat(w[2])) - ref) / abs(ref)) / eps(Float64)
        ec = e(O._faddeeva_w_cf_reim(x, y)); ew = e(weideman_only(x, y))
        ec > wc && (wc = ec; zc = (x, y)); ew > ww && (ww = ew; zw = (x, y))
    end
    @printf("%-30s %5d points: CF max %7.3g eps at (%.4g, %.4g); Weideman N = 40 there max %7.3g eps at (%.4g, %.4g)\n",
            label, length(pts), wc, zc..., ww, zw...)
    flush(stdout)
end
