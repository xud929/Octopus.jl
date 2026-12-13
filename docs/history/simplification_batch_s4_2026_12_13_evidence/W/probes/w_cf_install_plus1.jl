# w_cf_install_plus1.jl (unit W, 2026-12-13): installs `_faddeeva_w_cf_reim` with one level more than Johnson's fit
# (nu + 1) over the running Octopus (this process only; include at top level so the next top-level call runs in the
# newest world and both backends recompile). Generic in T as the src method is.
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
    nu = floor(c0 + c1 / (c2 * x + c3 * y + c4)) + one(T)          # one level more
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
