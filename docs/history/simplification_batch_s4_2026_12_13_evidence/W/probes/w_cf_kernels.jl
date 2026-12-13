# w_cf_kernels.jl (unit W, 2026-12-13): Johnson's continued fraction for w(z), y >= 0, Float64, as
# src/math/SpecialMath.jl's `_faddeeva_w_cf_reim` on 04d71c19 but for its term count: Johnson's form
# nu = floor(c0 + c1 / (c2 x + c3 y + c4)) with constants `c` and `extra` added to nu (nu - 1 levels).
# Included by w_cost.jl and the install files.
@inline function cf(zr::Float64, zi::Float64, c::NTuple{5,Float64}, extra::Float64)
    ispi = Octopus.FADDEEVA_WEIDEMAN_INVSQRTPI
    x = abs(zr); y = zi; xs = zr
    if x + y > 2.0e4
        if x + y > 2.0e8
            if x > y
                yax = y / xs; denom = ispi / (xs + yax * y); return denom * yax, denom
            else
                xya = xs / y; denom = ispi / (xya * xs + y); return denom, denom * xya
            end
        else
            dr = xs * xs - y * y - 0.5; di = 2 * xs * y; denom = ispi / (dr * dr + di * di)
            return denom * (xs * di - y * dr), denom * (xs * dr + y * di)
        end
    end
    nu = floor(c[1] + c[2] / (c[3] * x + c[4] * y + c[5])) + extra
    wr = xs; wi = y
    nu = 0.5 * (nu - 1.0)
    while nu > 0.4
        invden = nu / (wr * wr + wi * wi)
        wr, wi = xs - wr * invden, y + wi * invden
        nu -= 0.5
    end
    invden = ispi / (wr * wr + wi * wi)
    return invden * wi, invden * wr
end
const JOHNSON = (3.9, 11.398, 0.08254, 0.1421, 0.2023)
struct Cand
    c::NTuple{5,Float64}
    extra::Float64
end
(k::Cand)(x, y) = cf(x, y, k.c, k.extra)
