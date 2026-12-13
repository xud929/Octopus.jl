# rv4_wbase.jl (reviewer RV4, 2026-12-13): the base's (465e4705) Float64 w(z) as a module of its own, every helper and
# constant copied by value from src/math/SpecialMath.jl at 465e4705 (the Weideman tuple's 40 literals, its L and
# 1/sqrt(pi); the series' generator; Johnson's fraction with nu + 1; the reflection), so a tree that rewrites any of them
# is compared against the base's arithmetic, not against itself. Included by rv4_w_bitwise.jl and rv4_w_cost.jl.
module RV4Base
const WC = (-1.899694947394927e-15, 1.128073562364402e-15, 1.1357687198999241e-14, -5.409310282882142e-15, -7.074086260286855e-14, 1.37256205867155e-14, 4.5329666782606727e-13, 1.2031458219387989e-13, -2.907688342182867e-12, -2.7276023158200452e-12, 1.7714495214011192e-11, 3.47272670930455e-11, -9.055124450928292e-11, -3.5632339865976533e-10, 2.1086006347066517e-10, 3.0177805400090707e-9, 3.2497465180436973e-9, -1.8315616783040462e-8, -6.35177348504429e-8, 1.4198642399935674e-8, 5.912136951899494e-7, 1.483566113220078e-6, -1.0660138984947143e-6, -1.8007447144750956e-5, -5.591309264248318e-5, -3.939363145489569e-5, 0.0004398070159869668, 0.0027054056330737914, 0.010048186242783424, 0.029202916471241867, 0.07182361779074337, 0.15504263802479495, 0.29989437996150065, 0.5266528988277086, 0.8472174576593818, 1.2563815675765133, 1.7253830848179779, 2.201513794878312, 2.61605415276186, 2.8996245093897053)
const WL = 5.3182958969449885
const ISPI = 0.56418958354775628695
function series_coefficients(N::Integer)
    setprecision(BigFloat, 256) do
        c = Vector{BigFloat}(undef, N + 1)
        c[1] = 1
        c[2] = 2 / sqrt(BigFloat(pi))
        for n in 2:N
            c[n + 1] = c[n - 1] / (BigFloat(n) / 2)
        end
        Tuple(Float64.(reverse(c[2:end])))
    end
end
const SC = series_coefficients(39)
@inline cmul(ar, ai, br, bi) = (ar * br - ai * bi, ar * bi + ai * br)
@inline function cdiv(ar, ai, br, bi)
    invden = inv(br * br + bi * bi)
    return (ar * br + ai * bi) * invden, (ai * br - ar * bi) * invden
end
@inline function cexp(ar, ai)
    e = exp(ar)
    return e * cos(ai), e * sin(ai)
end
@inline function series(zr::T, zi::T) where {T<:Real}
    ar = -zi
    ai = zr
    qr = zero(T)
    qi = zero(T)
    for c in SC
        qr, qi = fma(qr, ar, fma(-qi, ai, T(c))), fma(qr, ai, qi * ar)
    end
    t = qi * ai
    return one(T) + fma(qr, ar, -t), fma(qr, ai, qi * ar)
end
@inline function cf(zr::T, zi::T) where {T<:Real}
    ispi = T(ISPI)
    x = abs(zr)
    y = zi
    xs = zr
    if x + y > T(2.0e4)
        if x + y > T(2.0e8)
            isinf(x) && isinf(y) && return zero(T), zero(T)
            if x > y
                yax = y / xs
                denom = ispi / (xs + yax * y)
                return denom * yax, denom
            else
                xya = xs / y
                denom = ispi / (xya * xs + y)
                return denom, denom * xya
            end
        else
            dr = xs * xs - y * y - T(0.5)
            di = 2 * xs * y
            denom = ispi / (dr * dr + di * di)
            return denom * (xs * di - y * dr), denom * (xs * dr + y * di)
        end
    end
    c0, c1, c2, c3, c4 = T(3.9), T(11.398), T(0.08254), T(0.1421), T(0.2023)
    nu = floor(c0 + c1 / (c2 * x + c3 * y + c4)) + one(T)
    wr = xs
    wi = y
    nu = T(0.5) * (nu - one(T))
    while nu > T(0.4)
        invden = nu / (wr * wr + wi * wi)
        wr, wi = xs - wr * invden, y + wi * invden
        nu -= T(0.5)
    end
    invden = ispi / (wr * wr + wi * wi)
    return invden * wi, invden * wr
end
@inline function upper(zr::T, zi::T) where {T<:Real}
    x = abs(zr)
    y = zi
    if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
        return cf(zr, y)
    end
    fma(x, x, y * y) < T(1.0) && return series(zr, zi)
    L = T(WL)
    denr = L + zi
    deni = -zr
    numr = L - zi
    numi = zr
    zrZ, ziZ = cdiv(numr, numi, denr, deni)
    pr = zero(T)
    pim = zero(T)
    for c in WC
        pr, pim = fma(pr, zrZ, fma(-pim, ziZ, T(c))), fma(pr, ziZ, pim * zrZ)
    end
    den2r, den2i = cmul(denr, deni, denr, deni)
    tr, ti = cdiv(2 * pr, 2 * pim, den2r, den2i)
    ir, ii = cdiv(T(ISPI), zero(T), denr, deni)
    return tr + ir, ti + ii
end
@inline function approx(zr::T, zi::T) where {T<:Real}
    if zi < zero(T)
        wr, wi = upper(-zr, -zi)
        er, ei = cexp(-zr * zr + zi * zi, -2 * zr * zi)
        return 2 * er - wr, 2 * ei - wi
    end
    return upper(zr, zi)
end
end
