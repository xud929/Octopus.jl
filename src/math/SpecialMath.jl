export faddeeva_w, faddeeva_w_approx, faddeeva_w_approx_reim,
       faddeeva_w_upper_reim, inverse_erf

using SpecialFunctions: erfcx, erfinv, erf

"""
    faddeeva_w(z)

Return the Faddeeva function `w(z) = exp(-z^2) * erfc(-im*z)`.

This CPU path uses the complex-scaled complementary error function from
`SpecialFunctions.jl`.
"""
@inline faddeeva_w(z) = erfcx(-im * z)

"""
    faddeeva_w(z::Complex{BigFloat}) -> Complex{BigFloat}

The Faddeeva function at the current `BigFloat` precision `p`
(`precision(BigFloat)`: 256 bits in a 256-bit reference run, 512 in its
check), the strong beam's exact route (`docs/design/rounding_simplification.md`,
section 3). `SpecialFunctions.erfcx` has no complex `BigFloat` method, and
Octopus defines none on it (no type piracy): this method owns the evaluation.
Four forms, chosen on `z = x + iy`, `r = |z|`:

- `r >= R_A(p) = sqrt((p + 30) ln 2)` (14.08 at 256 bits, 19.4 at 512), `y >= 0`:
  the asymptotic series `w = i/(sqrt(pi) z) sum_m (2m-1)!!/(2 z^2)^m` at `p + 32`
  bits, summed until a term is below `2^-(p+20)` of the sum; its smallest term,
  and the Stokes term `2 S e^{-z^2}` it omits, are about `e^{-r^2} <= 2^-(p+30)`
  there. A term growing first is an error, never a truncation.
- `y r >= 30`, `y >= 0`: the Laplace continued fraction
  `w = (i/sqrt(pi)) / (z - (1/2)/(z - 1/(z - (3/2)/(z - ...))))` by the
  modified Lentz method at `p + 32` bits, stopped when a step changes the value
  by less than `2^-(p+24)` (69 to 124 steps measured at 256 bits); more than
  2000 steps fall through to the next form.
- otherwise, `y >= 0` (near the real axis, and every small `r`): the Dawson
  integral form `w = e^{-z^2} (1 + (2i/sqrt(pi)) sum_n z^{2n+1}/(n! (2n+1)))`, the
  sum being `int_0^z e^{t^2} dt`, at a working precision
  `p + 2 log2(e) y^2 + log2(e) max(0, y^2 - x^2) + 2 log2(r + 2) + 40` (the sum
  cancels by at most `log2(e) (r^2 - max(x^2 - y^2, 0))` bits and the product by at
  most `log2(e) max(0, y^2 - x^2)` more), stopped past `n > 2 r^2 + 2`, where the
  term ratio is below 1/2 and the tail below the last term, once a term is below
  `2^-wp` of the sum. Its cancellation is `2 log2(e) y^2` bits where Taylor's
  series in `z` (unit M's `w_big`, the probe this replaces) cancels
  `log2(e) r^2`, so near the real axis it needs far fewer bits.
- `y < 0`: `w(z) = 2 e^{-z^2} - w(-z)`, both at `p + 64` bits.

The result is rounded to `p` bits. A non-finite argument (a lost particle's
NaN) returns the Float64 host's value widened, NaN for NaN. Accuracy: within `2^-256` relative of a
1024-bit evaluation of Taylor's series on unit M's 2508-point grid
(`x, y` in `[0, 14]`) and across every switch, at 256 and 512 bits
(`validation/faddeeva_bigfloat.jl`, its numbers in validation/README.md; the suite's
"The 256-bit Faddeeva function" testset holds a point of each form and each
switch). Cost at 256 bits: 0.1 to 1.4 ms on the Dawson form and 0.4
to 0.8 ms on the continued fraction (measured 2026-12-11), against `w_big`'s 0.14 to 4.0 ms
(the validation script measures both).

What this method does NOT make exact (the floors of the strong beam's
reference, `docs/experiences.md`, "A 256-bit reference is as exact as the
series inside the kernel"): the kick's `SQRTPI` and `SQRT2`
(`src/constants/Constants.jl`) are Float64 literals, so the 256-bit kick
multiplies by the Float64 values (a Float32 arm rounds them to `T`, the
reference widens the Float64 ones), and the round Gaussian's 7-term series
below `u = 0.01` (`_round_gaussian_force_scale`) is Float64-grade in BigFloat.
A 512-bit run shares both, so the reference's check cannot see them.

The device's form is untouched: a kernel calls `faddeeva_w_upper_reim` with
`Float32` or `Float64` arguments, and this method is reached by a `BigFloat`
argument only, on the host.
"""
function faddeeva_w(z::Complex{BigFloat})
    p = precision(BigFloat)
    # A non-finite argument (a lost particle's NaN coordinates, which the kernels carry
    # through) takes the Float64 host's answer, widened: NaN stays NaN, as in every
    # other precision. Until b6dff43 it threw a DomainError, which the rounding triage's
    # full run met on the composed line, whose aperture loses particles.
    (isfinite(real(z)) && isfinite(imag(z))) ||
        return Complex{BigFloat}(faddeeva_w(Complex{Float64}(Float64(real(z)), Float64(imag(z)))))
    if imag(z) < 0
        r = setprecision(BigFloat, p + 64) do
            zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
            2 * exp(-zz * zz) - faddeeva_w(-zz)
        end
        return Complex{BigFloat}(BigFloat(real(r)), BigFloat(imag(r)))
    end
    x = Float64(real(z))
    y = Float64(imag(z))
    r = hypot(x, y)
    w = if r >= _faddeeva_big_asymptotic_radius(p)
        _faddeeva_big_asymptotic(z, p)
    else
        cf = y * r >= 30 ? _faddeeva_big_continued_fraction(z, p) : nothing
        cf === nothing ? _faddeeva_big_dawson(z, p, x, y) : cf
    end
    return Complex{BigFloat}(BigFloat(real(w)), BigFloat(imag(w)))
end
faddeeva_w(x::BigFloat) = faddeeva_w(Complex{BigFloat}(x))

_faddeeva_big_asymptotic_radius(p::Integer) = sqrt((p + 30) * log(2.0))

function _faddeeva_big_asymptotic(z::Complex{BigFloat}, p::Int)
    return setprecision(BigFloat, p + 32) do
        zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        q = 1 / (2 * zz * zz)
        a = one(Complex{BigFloat})
        s = a
        tol = BigFloat(2)^(-(p + 20))
        m = 0
        prev = abs(a)
        while true
            m += 1
            a *= (2m - 1) * q
            s += a
            aa = abs(a)
            aa < tol * abs(s) && break
            aa > prev && throw(ArgumentError(
                "faddeeva_w(::Complex{BigFloat}): the asymptotic series' terms grow before 2^-(p+20) " *
                "at |z| = $(Float64(abs(z))) (p = $(p)); the radius sqrt((p + 30) ln 2) should exclude this"))
            prev = aa
        end
        im * s / (sqrt(BigFloat(pi)) * zz)
    end
end

function _faddeeva_big_continued_fraction(z::Complex{BigFloat}, p::Int)
    return setprecision(BigFloat, p + 32) do
        zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        tiny = Complex{BigFloat}(BigFloat(2)^(-4 * (p + 32)))
        tol = BigFloat(2)^(-(p + 24))
        f = zz
        C = f
        D = zero(Complex{BigFloat})
        for n in 1:2000
            a = -BigFloat(n) / 2
            D = zz + a * D
            iszero(D) && (D = tiny)
            C = zz + a / C
            iszero(C) && (C = tiny)
            D = inv(D)
            step = C * D
            f *= step
            abs(step - 1) < tol && return im / (sqrt(BigFloat(pi)) * f)
        end
        return nothing
    end
end

function _faddeeva_big_dawson(z::Complex{BigFloat}, p::Int, x::Float64, y::Float64)
    r2 = x * x + y * y
    log2e = 1.4426950408889634
    wp = p + ceil(Int, 2 * log2e * y * y + log2e * max(0.0, y * y - x * x) + 2 * log2(sqrt(r2) + 2) + 40)
    return setprecision(BigFloat, wp) do
        zz = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        z2 = zz * zz
        t = zz                   # z^{2n+1} / n!
        s = t
        tol = BigFloat(2)^(-wp)
        n = 0
        while true
            n += 1
            t = t * z2 / n
            term = t / (2n + 1)
            s += term
            n > 2 * r2 + 2 && abs(term) <= tol * abs(s) && break      # `<=`: at z = 0 the sum and every term are 0
        end
        e = exp(-z2)
        e + e * (2im / sqrt(BigFloat(pi))) * s
    end
end

const FADDEEVA_WEIDEMAN_L = 4.756828460010884
const FADDEEVA_WEIDEMAN_INVSQRTPI = 0.56418958354775628695
const FADDEEVA_WEIDEMAN_COEFFS = (
    -1.3025521217935973e-12,
    3.741291998426988e-12,
    8.027224718265558e-12,
    -2.1544363515424436e-11,
    -5.54421994425347e-11,
    1.165792323787329e-10,
    4.153751717583809e-10,
    -5.231007640937868e-10,
    -3.208014326405717e-9,
    8.124811240461938e-10,
    2.3797553774795865e-8,
    2.293044236434394e-8,
    -1.4813078923203715e-7,
    -4.184076397434344e-7,
    4.255833137983833e-7,
    4.401531732076136e-6,
    6.821031943091138e-6,
    -2.1409619205520203e-5,
    -0.00013075449254951188,
    -0.0002453298026994233,
    0.00039259136069880185,
    0.0045195411053458034,
    0.019006155784844825,
    0.05730440352983683,
    0.14060716226893633,
    0.2954445107150855,
    0.5460139720639329,
    0.9019254893647994,
    1.3455441692345438,
    1.8256696296324815,
    2.2635372999002663,
    2.5722534081245687,
)

"""
    faddeeva_w_approx_reim(zr, zi)

Return `(real(w), imag(w))` for the Faddeeva function using a fixed-order
Weideman rational approximation. This path uses scalar arithmetic only and is
intended for CUDA kernels.
"""
@inline function faddeeva_w_approx_reim(zr::T, zi::T) where {T<:Real}
    if zi < zero(T)
        wr, wi = faddeeva_w_upper_reim(-zr, -zi)
        er, ei = _cexp_reim(-zr * zr + zi * zi, -2 * zr * zi)
        return 2 * er - wr, 2 * ei - wi
    end
    return faddeeva_w_upper_reim(zr, zi)
end

"""
    faddeeva_w_upper_reim(zr, zi)

Branch-light Faddeeva `w(z)` approximation for `imag(z) >= 0`, returned as
`(real(w), imag(w))`. This is the CUDA beam-beam hot path: Bassetti-Erskine
calls only upper-half-plane arguments after taking absolute transverse
coordinates.
"""
@inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
    x = abs(zr)
    y = zi

    if y > T(7) || (x > T(6) && (y > T(0.1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
        return _faddeeva_w_cf_reim(zr, y)
    end

    L = T(FADDEEVA_WEIDEMAN_L)
    denr = L + zi
    deni = -zr
    numr = L - zi
    numi = zr
    zrZ, ziZ = _cdiv_reim(numr, numi, denr, deni)

    # `pim`, not `pi`: a local named `pi` shadows `Base.pi` for the rest of the
    # body, silently, and this is the CUDA beam-beam hot path -- anyone later
    # writing `T(pi)` here meaning the constant would get `T(0)` and a wrong
    # answer with no diagnostic (2026-08-05_b audit, U14-10). The values were
    # correct because pi is never needed in this scope; the hazard is that
    # nothing says so.
    pr = zero(T)
    pim = zero(T)
    for c in FADDEEVA_WEIDEMAN_COEFFS
        pr, pim = _cmul_reim(pr, pim, zrZ, ziZ)
        pr += T(c)
    end

    den2r, den2i = _cmul_reim(denr, deni, denr, deni)
    tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
    ir, ii = _cdiv_reim(T(FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
    return tr + ir, ti + ii
end

@inline function _faddeeva_w_cf_reim(zr::T, zi::T) where {T<:Real}
    ispi = T(FADDEEVA_WEIDEMAN_INVSQRTPI)
    x = abs(zr)
    y = zi
    xs = zr
    if x + y > T(4000)
        if x + y > T(1e7)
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
    nu = floor(c0 + c1 / (c2 * x + c3 * y + c4))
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

"""
    faddeeva_w_approx(z)

Return the Faddeeva function `w(z)` using the fixed-order Weideman rational
approximation. Complex-argument wrapper around
[`faddeeva_w_approx_reim`](@ref).
"""
@inline faddeeva_w_approx(z::Complex{T}) where {T<:Real} =
    complex(faddeeva_w_approx_reim(real(z), imag(z))...)

@inline function _cmul_reim(ar, ai, br, bi)
    return ar * br - ai * bi, ar * bi + ai * br
end

@inline function _cdiv_reim(ar, ai, br, bi)
    invden = inv(br * br + bi * bi)
    return (ar * br + ai * bi) * invden, (ai * br - ar * bi) * invden
end

@inline function _cexp_reim(ar, ai)
    e = exp(ar)
    return e * cos(ai), e * sin(ai)
end

"""Return the inverse error function using `SpecialFunctions.erfinv`."""
@inline inverse_erf(x) = erfinv(x)
