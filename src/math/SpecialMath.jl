export faddeeva_w, faddeeva_w_approx, faddeeva_w_approx_reim,
       faddeeva_w_upper_reim, inverse_erf

using SpecialFunctions: erfcx, erfinv, erf

"""
    faddeeva_w(z)

Return the Faddeeva function `w(z) = exp(-z^2) * erfc(-im*z)`.

For a `Float64` or `Float32` argument (real or complex) this is
[`faddeeva_w_approx_reim`](@ref), the one algorithm both backends evaluate:
the strong beam's host kick calls this method and its CUDA kernel calls
`faddeeva_w_upper_reim` on the same arguments in the same precision, so the
two backends differ by their arithmetic alone (the rounding simplification
batch, 2026-12-11, unit U3; until then the host evaluated `erfcx(-im*z)` from
SpecialFunctions, within 63 eps of the exact `w` on a 2508-point grid and 146
eps on a dense scan near the real axis, and the device the N = 32 Weideman
form, 1393 eps). Its accuracy and cost are in
[`faddeeva_w_upper_reim`](@ref).

A `Complex{BigFloat}` argument takes the 256-bit method below; a dual number
takes the holomorphic chain rule of the ForwardDiff extension, its value
evaluated by this function; any other number type (`Float16`, an integer
complex) is evaluated as `erfcx(-im*z)` by SpecialFunctions.
"""
@inline faddeeva_w(z::Complex{T}) where {T<:Union{Float32,Float64}} = complex(faddeeva_w_approx_reim(real(z), imag(z))...)
@inline faddeeva_w(x::Union{Float32,Float64}) = faddeeva_w(complex(x))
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
NaN) returns the Float64 method's value widened, NaN for NaN. Accuracy: within `2^-256` relative of a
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

The kernels' form is untouched: the host kick and the CUDA kernel evaluate
`faddeeva_w_upper_reim` with `Float32` or `Float64` arguments, and this method
is reached by a `BigFloat` argument only, on the host.
"""
function faddeeva_w(z::Complex{BigFloat})
    p = precision(BigFloat)
    # A non-finite argument (a lost particle's NaN coordinates, which the kernels carry
    # through) takes the Float64 method's answer, widened: NaN stays NaN, as in every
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

# Weideman's rational form (J. A. C. Weideman, SIAM J. Numer. Anal. 31 (1994) 1497) at N = 40:
# w(z) = 2 p(Z) / (L - iz)^2 + (1/sqrt(pi)) / (L - iz), Z = (L + iz)/(L - iz), p the degree-39
# polynomial below (highest degree first), L = sqrt(N / sqrt(2)). The coefficients are Weideman's
# 4N-point trigonometric sum of exp(-t^2) (L^2 + t^2), t = L tan(theta/2), evaluated in 512 bits and
# rounded to Float64 (`_faddeeva_weideman_coefficients`; the suite's "The Faddeeva function" testset
# recomputes them and holds this tuple to them). N = 40, not 32 (the device's form until the rounding
# simplification batch, unit U3, 2026-12-11): at N = 32 the truncation reaches 1393 eps on the real
# axis near x = 5; from N = 40 the rounding alone is left (N = 36: 34 eps; N = 38: 9.8; N = 40, 44,
# 48: 5.7 to 6.1 on a 33011-point scan near the real axis,
# docs/history/simplification_batch_s2_2026_12_11_evidence/U3/out/u3_candidates2.out).
const FADDEEVA_WEIDEMAN_N = 40
const FADDEEVA_WEIDEMAN_L = 5.3182958969449885
const FADDEEVA_WEIDEMAN_INVSQRTPI = 0.56418958354775628695
const FADDEEVA_WEIDEMAN_COEFFS = (
    -1.899694947394927e-15,
    1.128073562364402e-15,
    1.1357687198999241e-14,
    -5.409310282882142e-15,
    -7.074086260286855e-14,
    1.37256205867155e-14,
    4.5329666782606727e-13,
    1.2031458219387989e-13,
    -2.907688342182867e-12,
    -2.7276023158200452e-12,
    1.7714495214011192e-11,
    3.47272670930455e-11,
    -9.055124450928292e-11,
    -3.5632339865976533e-10,
    2.1086006347066517e-10,
    3.0177805400090707e-9,
    3.2497465180436973e-9,
    -1.8315616783040462e-8,
    -6.35177348504429e-8,
    1.4198642399935674e-8,
    5.912136951899494e-7,
    1.483566113220078e-6,
    -1.0660138984947143e-6,
    -1.8007447144750956e-5,
    -5.591309264248318e-5,
    -3.939363145489569e-5,
    0.0004398070159869668,
    0.0027054056330737914,
    0.010048186242783424,
    0.029202916471241867,
    0.07182361779074337,
    0.15504263802479495,
    0.29989437996150065,
    0.5266528988277086,
    0.8472174576593818,
    1.2563815675765133,
    1.7253830848179779,
    2.201513794878312,
    2.61605415276186,
    2.8996245093897053,
)

"""
    _faddeeva_weideman_coefficients(N) -> (coefficients::NTuple{N,Float64}, L::Float64)

Weideman's N coefficients (highest degree first) and `L = sqrt(N / sqrt(2))`, evaluated in 512-bit
`BigFloat` and rounded to Float64: the source `FADDEEVA_WEIDEMAN_COEFFS` and `FADDEEVA_WEIDEMAN_L`
were printed from, and the suite holds them to it (Weideman 1994's `cef`: `a_n = (1/2M) sum_k f_k
cos(pi n k / M)`, `M = 2N`, over `theta_k = k pi / M`, `f = exp(-t^2) (L^2 + t^2)`,
`t = L tan(theta/2)`, `f = 0` at `theta = -pi`). Host only.
"""
function _faddeeva_weideman_coefficients(N::Integer)
    return setprecision(BigFloat, 512) do
        M = 2N
        L = sqrt(BigFloat(N) / sqrt(BigFloat(2)))
        f = Vector{BigFloat}(undef, 2M)
        for k in 0:(2M - 1)
            kk = k < M ? k : k - 2M
            if kk == -M
                f[k + 1] = zero(BigFloat)
            else
                t = L * tan(kk * BigFloat(pi) / (2M))
                f[k + 1] = exp(-t * t) * (L * L + t * t)
            end
        end
        a = [sum(f[k + 1] * cos(BigFloat(pi) * n * k / M) for k in 0:(2M - 1)) / (2M) for n in 1:N]
        (Tuple(Float64.(reverse(a))), Float64(L))
    end
end

"""
    faddeeva_w_approx_reim(zr, zi)

Return `(real(w), imag(w))` of the Faddeeva function at `z = zr + i zi`, in the
precision of the arguments, by scalar arithmetic only (CUDA-compilable): for
`zi >= 0` [`faddeeva_w_upper_reim`](@ref), below the real axis the reflection
`w(z) = 2 exp(-z^2) - w(-z)`. This is the function [`faddeeva_w`](@ref)
evaluates for a `Float32` or `Float64` argument. A `Float32` argument is
evaluated in Float64 and rounded, as by `faddeeva_w_upper_reim`.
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

The Faddeeva function `w(z)` for `imag(z) >= 0`, returned as
`(real(w), imag(w))`: the one algorithm the strong beam's Bassetti-Erskine
kick evaluates on both backends (the host through [`faddeeva_w`](@ref), the
CUDA kernel directly; the kick takes absolute transverse coordinates, so only
upper-half-plane arguments reach it). Scalar arithmetic, generic in the
precision of the arguments, branch-light, CUDA-compilable.

Two forms: Johnson's continued fraction (the Faddeeva package's `w`, with the
number of terms his fit chooses) where `y > 7`, or `x > 6` with `y > 1`, or
`x > 8` with `y > 1e-10`, or `x > 28` (`x = |zr|`, `y = zi`); elsewhere
Weideman's rational form at N = 40 (1994), its polynomial by fused Horner steps
(`fma`). Johnson hands over at `x > 6` with `y > 0.1`; between `y = 0.1` and 1
at `x` in (6, 8] his fraction reads up to 10.7 eps and Weideman's N = 40 form
2.5 (`U3/out/u3_cf_edge.out`), so that band is Weideman's.

Accuracy against the 256-bit `faddeeva_w(::Complex{BigFloat})`, as
`|w - w_exact| / |w_exact|`: in Float64 at most 4.1 eps on unit M's 2508-point
grid (`x, y` in [0, 14]), 2.7 on its 248-point ring (`|z|` in [6, 40]), 4.6 on
a 33011-point scan near the real axis (`x` in [0, 30], 11 heights), 2.6 on 4000
random points of [0, 30] x [0, 8] (SpecialFunctions' `erfcx(-im z)`: 62.6,
59.4, 145.6 and 47.6), 3.3 on 17615 points along the continued fraction's
edges, 6.8 on a 120801-point sweep of [0, 60] x [0, 20] and 2.3 on a ring of
`|z|` from 40 to 1e300 (`docs/history/simplification_batch_s2_2026_12_11_evidence/U3/out/`,
`u3_src_accuracy.out`, `u3_far.out`). Host cost
66 ns per call in Float64 where the kick evaluates it (`x, y` in [0, 6]),
against `erfcx`'s 135 ns; 25 ns in the continued fraction's region.

A `Float32` argument is evaluated in Float64 and rounded (0.48 eps of Float32 at
most on the grid, against 3.4 evaluated in Float32): the nearly round beam's
kick, the difference of two close Faddeeva values, amplifies the evaluation's
own rounding, and evaluated in Float32 the host arm read 1.01 and 1.17 times
the exact bound C_A max(envX, 1) at eta 0.05 and 0.07 over 3 turns on 2000
particles, against 0.22 and 0.19 widened (the CUDA arm 0.24 and 0.20; the
host's `erfcx`, computing in Float64 as well, read 0.17 and 0.19;
`U3/out/u3_instances_new_f32native.out`, `u3_instances_new_f32wide.out`).
On the device this costs a Float32 kernel its FP64 rate: the strong beam's
Float32 CUDA kick 1.60 to 1.74 ns per particle per slice against 0.26 to 0.30
on the base tree (1e6 particles, 1 and 5 slices, RTX 4500 Ada), and a Float32
turn of a 40-element ring with a 5-slice beam 24.0 ns per particle against 5.57
(5.87 evaluated in Float32); Float64 kicks and every CPU kick cost what they did
(`U3/out/u3_cost_src.out`, `u3_cost_native-f32.out`, `u3_cost_base.out`).
"""
@inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
    x = abs(zr)
    y = zi

    if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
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
    # The Horner steps p <- p Z + c are fused by `fma`, never `muladd`: a
    # `muladd` may or may not fuse, and the compiler's constant folding did not
    # where the CPU's code did (one ulp apart on a literal argument, unit U3);
    # `fma` rounds once on every backend and in every context.
    pr = zero(T)
    pim = zero(T)
    for c in FADDEEVA_WEIDEMAN_COEFFS
        pr, pim = fma(pr, zrZ, fma(-pim, ziZ, T(c))), fma(pr, ziZ, pim * zrZ)
    end

    den2r, den2i = _cmul_reim(denr, deni, denr, deni)
    tr, ti = _cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
    ir, ii = _cdiv_reim(T(FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
    return tr + ir, ti + ii
end

# Float32 evaluates in Float64 and rounds (the docstring above): one method on both backends.
@inline function faddeeva_w_upper_reim(zr::Float32, zi::Float32)
    wr, wi = faddeeva_w_upper_reim(Float64(zr), Float64(zi))
    return Float32(wr), Float32(wi)
end
@inline function faddeeva_w_approx_reim(zr::Float32, zi::Float32)
    wr, wi = faddeeva_w_approx_reim(Float64(zr), Float64(zi))
    return Float32(wr), Float32(wi)
end

# Johnson's continued fraction for w(z), y >= 0, with his fit of the number of terms. Its two
# shortcuts, w = i z / (sqrt(pi) (z^2 - 1/2)) (relative truncation about 1/(2 |z|^4)) and
# w = i / (sqrt(pi) z) (about 1/(2 |z|^2)), start at x + y = 2e4 and 2e8, where that truncation is
# below eps(Float64)/8; Johnson's 4000 and 1e7 left 29 and 23 eps at |z| = 3000 and 1e7 (unit U3,
# 2026-12-11, docs/history/simplification_batch_s2_2026_12_11_evidence/U3/out/u3_far.out).
@inline function _faddeeva_w_cf_reim(zr::T, zi::T) where {T<:Real}
    ispi = T(FADDEEVA_WEIDEMAN_INVSQRTPI)
    x = abs(zr)
    y = zi
    xs = zr
    if x + y > T(2.0e4)
        if x + y > T(2.0e8)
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

Return the Faddeeva function `w(z)` by [`faddeeva_w_approx_reim`](@ref) (the
N = 40 Weideman form inside Johnson's continued fraction), a complex-argument
wrapper; for a `Float32` or `Float64` argument the same value as
[`faddeeva_w`](@ref).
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
