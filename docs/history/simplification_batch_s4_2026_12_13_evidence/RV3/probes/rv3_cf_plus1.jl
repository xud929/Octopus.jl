# rv3_cf_plus1.jl (reviewer RV3, 2026-12-13; a copy of RV2's rv2_cf_plus1.jl): `_faddeeva_w_cf_reim` with one more term than Johnson's fit (nu + 1),
# installed into the running Octopus by `@eval` (this process only); the same method as src/math/SpecialMath.jl's but
# for the one marked line. Included by rv2_w_instance_reach.jl and rv2_w_nearround_rows.jl's second half.
@eval Octopus @inline function _faddeeva_w_cf_reim(zr::T, zi::T) where {T<:Real}
    ispi = T(FADDEEVA_WEIDEMAN_INVSQRTPI)
    x = abs(zr); y = zi; xs = zr
    if x + y > T(2.0e4)
        if x + y > T(2.0e8)
            if x > y
                yax = y / xs; denom = ispi / (xs + yax * y); return denom * yax, denom
            else
                xya = xs / y; denom = ispi / (xya * xs + y); return denom, denom * xya
            end
        else
            dr = xs * xs - y * y - T(0.5); di = 2 * xs * y; denom = ispi / (dr * dr + di * di)
            return denom * (xs * di - y * dr), denom * (xs * dr + y * di)
        end
    end
    c0, c1, c2, c3, c4 = T(3.9), T(11.398), T(0.08254), T(0.1421), T(0.2023)
    nu = floor(c0 + c1 / (c2 * x + c3 * y + c4)) + one(T)          # the one change: one more term
    wr = xs; wi = y
    nu = T(0.5) * (nu - one(T))
    while nu > T(0.4)
        invden = nu / (wr * wr + wi * wi)
        wr, wi = xs - wr * invden, y + wi * invden
        nu -= T(0.5)
    end
    invden = ispi / (wr * wr + wi * wi)
    return invden * wi, invden * wr
end
