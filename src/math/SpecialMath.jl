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
evaluated in Float32 arithmetic (`faddeeva_w_upper_reim`'s Float32 method,
within 0.5 eps of Float32 above the real axis, with no Float64 operation on
either backend). Below the real axis the reflection's `exp`, `sin` and `cos` are
each backend's own: the device's Float32 `sin` and `cos` hold two double
multiplies in their argument reduction, and the device differs from the host by
up to 2 ulps of |w| there (the second review pass's lead RV2-13,
`docs/history/simplification_batch_s3_2026_12_12_evidence/RV2/out/rv2_w32_approx_ir_f6snap.out`). Below the real axis,
outside the strong beam's domain (its kick takes absolute coordinates), the
reflection's `exp(-z^2)` carries the rounding of `-z^2` and the difference
cancels: up to 36 eps of Float32 on 294 points of x in [0, 5], -y in
[1e-3, 3] (58 above 1 eps), where the Float64 evaluation rounded, Float32's
method from 2026-12-11 to 2026-12-12, read 0.49 (unit F6,
`docs/history/simplification_batch_s3_2026_12_12_evidence/F6/out/f6_accuracy_final.out`).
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

Three forms: the Maclaurin series `w = sum_n (iz)^n / Gamma(n/2 + 1)` at
`|z| < 1` (39 terms, `_faddeeva_w_series_reim`); Johnson's continued
fraction (the Faddeeva package's `w`, with one level more than his fit of the
number of terms, which is sized for about 1e-13) where `y > 7`, or `x > 6`
with `y > 1`, or `x > 8` with `y > 1e-10`, or `x > 28` (`x = |zr|`,
`y = zi`); elsewhere Weideman's rational form at N = 40 (1994), its
polynomial by fused Horner steps (`fma`). Johnson hands over at `x > 6` with
`y > 0.1`; between `y = 0.1` and 1 at `x` in (6, 8] his fraction reads up to
10.7 eps and Weideman's N = 40 form 2.5 (`U3/out/u3_cf_edge.out`), so that
band is Weideman's. Near the origin Weideman's form reads 4 to 6 eps (its 40
Horner steps on the unit circle), which the strong beam's kick multiplies by
about `2 / (R sqrt(eta))` near the axis of an elliptic beam (the third
review pass of the rounding simplification batch, lead RV3-1): the series
reads within its rounding there.

Accuracy against the 256-bit `faddeeva_w(::Complex{BigFloat})`, as
`|w - w_exact| / |w_exact|`: in Float64 at most 4.1 eps on unit M's 2508-point
grid (`x, y` in [0, 14]), 2.7 on its 248-point ring (`|z|` in [6, 40]), 4.6 on
a 33011-point scan near the real axis (`x` in [0, 30], 11 heights), 2.6 on 4000
random points of [0, 30] x [0, 8] (SpecialFunctions' `erfcx(-im z)`: 62.6,
59.4, 145.6 and 47.6), 3.3 on 17615 points along the continued fraction's
edges, 6.8 on a 120801-point sweep of [0, 60] x [0, 20] and 2.3 on a ring of
`|z|` from 40 to 1e300 (`docs/history/simplification_batch_s2_2026_12_11_evidence/U3/out/`,
`u3_src_accuracy.out`, `u3_far.out`); on the continued fraction's region at
every angle, at most 1.95 eps on 13926 points of `|z|` in [5, 3e4) (161 radii
x 91 angles), 1.86 on 19036 random points and 1.81 on 108432 points of a dense
grid of `|z|` in [10, 400] (`docs/history/simplification_batch_s4_2026_12_13_evidence/W/out/w_cf_terms.out`),
and 2.61 on the fraction's own edge `x = 6`, `y` just above 1 (the third
review pass, lead RV3-6); the series at `|z| < 1` at most 3.54 eps on the
upper half plane (toward `|z| = 1` on the imaginary axis, where it
alternates), 0.80 below `|z| = 0.5` and 0.25 below 0.01 (Weideman's form read
4.3 to 5.6 there; `W/out/w_origin.out`, `w_series_check.out`). Until 2026-12-13 the fraction
took Johnson's fitted count itself, one level short at 10 <= `|z|` < 160 (the
zone a nearly round beam's tails and the near-round switch's elliptic side
reach): up to 23.5 eps there on the first grid and 32.0 on the dense one (the
third session's second review pass, lead RV2-1). The CUDA kernel evaluates
this function: the series to the bit, the device against the host within 2.6
eps of `|w|` on a grid of `|z|` from 1e-4 to 1e9 (the PTX backend contracts a
multiply feeding an add in Weideman's form and the fraction) and 4.47 at the
fraction's `x + y > 2e8` shortcut on a wider one (RV3-6), each within 5.0 eps
of the 256-bit w (`W/out/w_device64.out`, `w_series_check.out`). Host cost 66
ns per call in Float64 where the kick evaluates it (`x, y` in [0, 6]), against
`erfcx`'s 135 ns; 49 ns in the series (Weideman's form 62 there); 13 to 26 ns
in the continued fraction's region (26 in the zone `20 <= |z| < 160`, 1.7 ns
for the level added; `W/out/w_cost_base.out`).

A `Float32` argument takes its own algorithm, in Float32 arithmetic with no
Float64 operation (the rounding simplification batch's third session, unit F6,
2026-12-12; the method below this one): Weideman's form at N = 22 for
`|z| < 6` and the asymptotic series at 8 terms above, their truncations below
0.01 eps of Float32, evaluated in double words (pairs of Float32) where the
rounding is made: `u = 1/(L - iz)` and `Z = 2Lu - 1`, the last 8 of the 22
Horner steps compensated, `w = u (2 p u + 1/sqrt(pi))`, and the series' leading
`i/(sqrt(pi) z)`; one rounding per part at the end. It reads at most 0.50 eps
of Float32 from the 256-bit w, as the Float64 evaluation rounded did, over the
same point sets and the near-round arguments (both arguments of the kick at
eta 0.02 to 0.8, 126333 points); evaluated in Float32 the N = 40 form reads
4.7 and the same form at N = 22 with plain steps 3.8
(`docs/history/simplification_batch_s3_2026_12_12_evidence/F6/out/f6_accuracy_*.out`;
the far field 0.58 up to `|z|` = 1e35, and 1.29 at `|z|` = 1e38, where w is
subnormal, as the Float64 evaluation's 1.28). The nearly round beam's kick, the difference of
two close Faddeeva values, amplifies w's own rounding by about 1/eta: the
Float32 N = 40 form evaluated in Float32 read 1.01 to 1.22 times the exact
bound C_A max(envX, 1) at eta 0.04 to 0.07 over 3 turns on 2000 particles
(unit U3's numbers and F6's), the Float64 evaluation 0.29 at worst, and this
algorithm reads what the Float64 evaluation read on every strong-beam row of
the instance set (the host arm 0.29 at worst, the CUDA arm 0.24, CPU against
CUDA 0.58 of G on the composed line; `F6/out/rows_*.out`). The device
rounds every step as the host does (the helpers' comment), bitwise on the
probe's 236683 points.

Cost (RTX 4500 Ada, 1e6 particles, each alternative in one process with it,
three runs, the GPU idle before every measurement, other units' contexts on it;
`F6/out/f6_cost_final.out`, `f6_cost_final_repeat.out`, `f6_cost_rebased.out`):
the strong beam's Float32 CUDA kick 0.20 / 0.16 ns per particle per slice (1 / 5
slices), against 1.69 to 1.74 / 1.60 for the Float64 evaluation it replaces and
0.29 to 0.30 / 0.25 to 0.26 on the tree before unit U3; a Float32 turn of a
40-element ring with a 5-slice beam 5.0 to 5.5 ns per particle against 23.6 to
24.1 and 5.8 to 6.1 (the ring alone 3.6 to 4.0). The double words cost a CPU their latency: the
Float32 CPU kick 43 to 45 / 35 ns per particle per slice at 16 threads against
35 / 24 to 25 for the Float64 evaluation (Float64's own 30 to 36 / 22 to 25);
one host call 111 to 120 ns where the kick evaluates it (x, y in [0, 6])
against 73 to 81, 24 to 41 against 30 to 34 above |z| = 6 (one thread,
`f6_accuracy_round2.out`, `f6_accuracy_final.out`). Float64 kicks cost what
they did.
"""
@inline function faddeeva_w_upper_reim(zr::T, zi::T) where {T<:Real}
    x = abs(zr)
    y = zi

    if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
        return _faddeeva_w_cf_reim(zr, y)
    end
    fma(x, x, y * y) < T(FADDEEVA_W64_SERIES_R2) && return _faddeeva_w_series_reim(zr, zi)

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

# ---------------------------------------------------------------------------
# Float32: its own algorithm in Float32 arithmetic (the rounding simplification batch's third session, unit F6,
# 2026-12-12; the owner's answer 1 of that session). One method on both backends; no Float64 operation above the real
# axis (the reflection below it, `faddeeva_w_approx_reim`, takes each backend's exp, sin and cos).
# ---------------------------------------------------------------------------
# Weideman's form at N = 22 (its truncation 1.1e-9 relative on |z| <= 9, 0.009 eps of Float32; N = 20 reads 0.05 eps,
# F6/out/f6_truncation.out) at L = Float32(sqrt(22 / sqrt(2))), a Float32 number the kernel holds exactly, the
# coefficients computed for that L in 512 bits (`_faddeeva_weideman_coefficients32`, the one source; the suite holds
# these tuples to it), highest degree first: the first 14 steps of Horner's rule plain (coefficients below 2e-3), the
# last 8 compensated, those coefficients held as Float32 pairs (hi, lo); compensating the last 6 already read as all 22
# on every point set, the last 4 0.56 eps (F6/out/f6_accuracy_round2.out). Above |z| = 6 the asymptotic series at 8
# terms (truncation 9e-10 relative, F6/out/f6_truncation.out).
const FADDEEVA_W32_N = 22
const FADDEEVA_W32_L = 3.9441538f0
const FADDEEVA_W32_COEFFS_PLAIN = (1.1208677f-8, -2.0899413f-9, -6.8031305f-8, -2.9561857f-9, 4.3560158f-7, 2.660825f-7,
    -2.789315f-6, -4.634765f-6, 1.5013721f-5, 5.8772443f-5, -1.3743828f-5, -0.0005360303f0, -0.0013180624f0,
    0.00095018244f0)
const FADDEEVA_W32_COEFFS_HI = (0.017569048f0, 0.072755896f0, 0.20310058f0, 0.44562292f0, 0.8143673f0, 1.2760668f0,
    1.7427443f0, 2.0941732f0)
const FADDEEVA_W32_COEFFS_LO = (8.6669544f-10, -4.1439033f-10, 5.528836f-9, -1.2696826f-9, 1.8533177f-8, 8.674782f-9,
    -3.5978253f-8, -7.644559f-8)
const FADDEEVA_W32_INVSQRTPI = (0.5641896f0, -2.9317691f-8)
const FADDEEVA_W32_ASYMPTOTIC_R2 = 36.0f0
const FADDEEVA_W32_ASYMPTOTIC_TERMS = 8

"""
    _faddeeva_weideman_coefficients32() -> (plain, hi, lo, L::Float32)

The Float32 form's constants, computed: `L = Float32(sqrt(22 / sqrt(2)))`, Weideman's 22
coefficients for that `L` (Float32 L exactly, as `BigFloat`) in 512-bit `BigFloat`
(`_faddeeva_weideman_coefficients`' sum), highest degree first, rounded to Float32 (`hi`)
with the remainders (`lo`); `plain` the first 14 high parts, `hi` and `lo` the last 8.
The source `FADDEEVA_W32_COEFFS_*` and `FADDEEVA_W32_L` were printed from; the suite holds
them to it. Host only.
"""
function _faddeeva_weideman_coefficients32()
    N = FADDEEVA_W32_N
    m = length(FADDEEVA_W32_COEFFS_HI)
    return setprecision(BigFloat, 512) do
        L = Float32(sqrt(BigFloat(N) / sqrt(BigFloat(2))))
        Lb = BigFloat(L)
        M = 2N
        f = Vector{BigFloat}(undef, 2M)
        for k in 0:(2M - 1)
            kk = k < M ? k : k - 2M
            if kk == -M
                f[k + 1] = zero(BigFloat)
            else
                t = Lb * tan(kk * BigFloat(pi) / (2M))
                f[k + 1] = exp(-t * t) * (Lb * Lb + t * t)
            end
        end
        a = reverse([sum(f[k + 1] * cos(BigFloat(pi) * n * k / M) for k in 0:(2M - 1)) / (2M) for n in 1:N])
        hi = Float32.(a)
        lo = Float32.(a .- BigFloat.(hi))
        (Tuple(hi[1:(N - m)]), Tuple(hi[(N - m + 1):N]), Tuple(lo[(N - m + 1):N]), L)
    end
end

# Error-free transformations in the arguments' precision (Float32 here): a sum and a product as a pair (value,
# rounding error), exact (Knuth's TwoSum; Dekker's Fast2Sum for |a| >= |b|; the product's error by `fma`). The
# product is `fma(a, b, 0)`, not `a * b`: the PTX backend contracts a multiply feeding an add into one `fma`
# (`a * b + 1` compiles to `fma.rn.f32`), which would round a TwoSum of a product differently on the device than on
# the host; an `fma` is not contracted again, and `fma(a, b, +0)` is not folded to a multiply (it differs at -0). Every
# other product that feeds an add below is an `fma`'s operand, so the device rounds every step as the host does
# (bitwise on 236683 points, F6/out/f6_device_*.out; the precedent is `_mul_rn`).
@inline _faddeeva_two_sum(a, b) = (s = a + b; bb = s - a; (s, (a - (s - bb)) + (b - bb)))
@inline _faddeeva_fast_two_sum(a, b) = (s = a + b; (s, b - (s - a)))
@inline _faddeeva_two_prod(a, b) = (p = fma(a, b, zero(a)); (p, fma(a, b, -p)))
# double words (pairs hi + lo): products (Joldes, Muller and Popescu 2017, Alg. 12 and 9 with fma), normalized
@inline function _faddeeva_dw_mul(ah, al, bh, bl)
    ch, cl = _faddeeva_two_prod(ah, bh)
    return _faddeeva_fast_two_sum(ch, cl + fma(ah, bl, al * bh))
end
@inline function _faddeeva_dw_mul_fp(ah, al, b)
    ch, cl = _faddeeva_two_prod(ah, b)
    return _faddeeva_fast_two_sum(ch, fma(al, b, cl))
end
# a complex product of double words, each part normalized by TwoSum (a cancelling real part stays exact)
@inline function _faddeeva_dw_cmul(arh, arl, aih, ail, brh, brl, bih, bil)
    p1, e1 = _faddeeva_two_prod(arh, brh)
    p2, e2 = _faddeeva_two_prod(aih, bih)
    sr, fr = _faddeeva_two_sum(p1, -p2)
    lr = (e1 - e2) + fr + (fma(arh, brl, arl * brh) - fma(aih, bil, ail * bih))
    p3, e3 = _faddeeva_two_prod(arh, bih)
    p4, e4 = _faddeeva_two_prod(aih, brh)
    si, fi = _faddeeva_two_sum(p3, p4)
    li = (e3 + e4) + fi + (fma(arh, bil, arl * bih) + fma(aih, brl, ail * brh))
    rh, rl = _faddeeva_two_sum(sr, lr)
    ih, il = _faddeeva_two_sum(si, li)
    return rh, rl, ih, il
end
# 1 / (h + l) as a double word: the quotient's residual by fma, one Newton correction
@inline function _faddeeva_dw_inv(h, l)
    r = one(h) / h
    e = fma(-l, r, fma(-h, r, one(h)))
    return r, r * e
end

# Horner's rule p <- p Z + c over a tuple (highest degree first), plain (fused steps)
@inline _faddeeva_w32_horner(pr::T, pim::T, Zr::T, Zi::T, ::Tuple{}) where {T} = (pr, pim)
@inline function _faddeeva_w32_horner(pr::T, pim::T, Zr::T, Zi::T, c::Tuple) where {T}
    pr, pim = fma(pr, Zr, fma(-pim, Zi, first(c))), fma(pr, Zi, pim * Zr)
    return _faddeeva_w32_horner(pr, pim, Zr, Zi, Base.tail(c))
end
# ... and compensated (Graillat, Langlois and Louvet's CompHorner in complex form, Z = Zh + Zl a double word, the
# coefficients hi + lo): (sr, si) the Horner sum in T, (er, ei) the second Horner sum of every step's rounding errors,
# Z's low part and the coefficients' low parts; p = s + e to about eps^2.
@inline _faddeeva_w32_comp_horner(sr::T, si::T, er::T, ei::T, Zrh::T, Zih::T, Zrl::T, Zil::T, ::Tuple{}, ::Tuple{}) where {T} =
    (sr, si, er, ei)
@inline function _faddeeva_w32_comp_horner(sr::T, si::T, er::T, ei::T, Zrh::T, Zih::T, Zrl::T, Zil::T,
                                           ch::Tuple, cl::Tuple) where {T}
    p1, e1 = _faddeeva_two_prod(sr, Zrh)
    p2, e2 = _faddeeva_two_prod(si, Zih)
    p3, e3 = _faddeeva_two_prod(sr, Zih)
    p4, e4 = _faddeeva_two_prod(si, Zrh)
    qr, f1 = _faddeeva_two_sum(p1, -p2)
    qi, f2 = _faddeeva_two_sum(p3, p4)
    nsr, g1 = _faddeeva_two_sum(qr, first(ch))
    lr = ((e1 - e2) + (f1 + g1)) + (first(cl) + fma(sr, Zrl, -(si * Zil)))
    li = (e3 + e4) + f2 + fma(sr, Zil, si * Zrl)
    ner = fma(er, Zrh, fma(-ei, Zih, lr))
    nei = fma(er, Zih, fma(ei, Zrh, li))
    return _faddeeva_w32_comp_horner(nsr, qi, ner, nei, Zrh, Zih, Zrl, Zil, Base.tail(ch), Base.tail(cl))
end

# Weideman's form for |z| < 6: u = 1/(L - i z) = (a + i x)/D (a = L + y, D = a^2 + x^2) and Z = 2 L u - 1 as double
# words; the polynomial (14 plain steps, 8 compensated); w = u (2 p u + 1/sqrt(pi)) by double-word products; one
# rounding per part at the end.
@inline function _faddeeva_w32_weideman(x::Float32, y::Float32)
    L = FADDEEVA_W32_L
    ah, al = _faddeeva_two_sum(L, y)
    a2h, a2l = _faddeeva_two_prod(ah, ah)
    a2l = fma(2.0f0 * ah, al, a2l)
    x2h, x2l = _faddeeva_two_prod(x, x)
    Dh, t = _faddeeva_two_sum(a2h, x2h)
    Dh, Dl = _faddeeva_fast_two_sum(Dh, t + (a2l + x2l))
    r, rl = _faddeeva_dw_inv(Dh, Dl)
    urh, url = _faddeeva_dw_mul(ah, al, r, rl)
    uih, uil = _faddeeva_dw_mul_fp(r, rl, x)
    L2 = 2.0f0 * L
    ph, pl = _faddeeva_two_prod(L2, urh)
    Zrh, t2 = _faddeeva_two_sum(ph, -1.0f0)
    Zrh, Zrl = _faddeeva_fast_two_sum(Zrh, t2 + fma(L2, url, pl))
    Zih, Zil = _faddeeva_two_prod(L2, uih)
    Zih, Zil = _faddeeva_fast_two_sum(Zih, fma(L2, uil, Zil))
    pr, pim = _faddeeva_w32_horner(0.0f0, 0.0f0, Zrh, Zih, FADDEEVA_W32_COEFFS_PLAIN)
    sr, si, er, ei = _faddeeva_w32_comp_horner(pr, pim, 0.0f0, 0.0f0, Zrh, Zih, Zrl, Zil,
                                               FADDEEVA_W32_COEFFS_HI, FADDEEVA_W32_COEFFS_LO)
    prh, prl = _faddeeva_two_sum(sr, er)
    pih, pil = _faddeeva_two_sum(si, ei)
    vrh, vrl, vih, vil = _faddeeva_dw_cmul(prh, prl, pih, pil, urh, url, uih, uil)
    ch, cl = FADDEEVA_W32_INVSQRTPI
    vrh, t3 = _faddeeva_two_sum(2.0f0 * vrh, ch)
    vrh, vrl = _faddeeva_fast_two_sum(vrh, t3 + (2.0f0 * vrl + cl))
    wrh, wrl, wih, wil = _faddeeva_dw_cmul(urh, url, uih, uil, vrh, vrl, 2.0f0 * vih, 2.0f0 * vil)
    return wrh + wrl, wih + wil
end

# The asymptotic series for |z| >= 6: w = i/(sqrt(pi) z) (1 + s), s = sum_{k=1}^{8} (2k-1)!! (2 z^2)^-k (|s| < 0.014,
# so s in plain Float32); the leading term (y + i x)/(sqrt(pi) |z|^2) as a double word. Above |z| = 2^62 the leading
# term alone, on the arguments scaled by 2^-70 (|z|^2 would overflow; at 2^-70 not even floatmax^2 + floatmax^2 does).
const FADDEEVA_W32_HUGE = ldexp(1.0f0, 62)
const FADDEEVA_W32_SCALE = ldexp(1.0f0, -70)
@inline function _faddeeva_w32_asymptotic(x::Float32, y::Float32)
    ch, cl = FADDEEVA_W32_INVSQRTPI
    huge = max(abs(x), y) >= FADDEEVA_W32_HUGE         # `huge`, not `big`: no local shadows Base.big
    # an infinite argument: w's limit, 0 (as the Float64 path's shortcut gives, (Inf, Inf) included since unit S of the
    # batch's fourth session), not the double words' `Inf - Inf`
    huge && (isinf(x) || isinf(y)) && return 0.0f0, 0.0f0
    sc = huge ? FADDEEVA_W32_SCALE : 1.0f0
    xs = x * sc
    ys = y * sc
    x2h, x2l = _faddeeva_two_prod(xs, xs)
    y2h, y2l = _faddeeva_two_prod(ys, ys)
    nh, t = _faddeeva_two_sum(x2h, y2h)
    nh, nl = _faddeeva_fast_two_sum(nh, t + (x2l + y2l))
    r, rl = _faddeeva_dw_inv(nh, nl)
    qh, ql = _faddeeva_dw_mul(ch, cl, r, rl)
    wrh, wrl = _faddeeva_dw_mul_fp(qh, ql, ys)
    wih, wil = _faddeeva_dw_mul_fp(qh, ql, xs)
    if huge
        return (wrh + wrl) * sc, (wih + wil) * sc
    end
    gr = ys * r                                         # i / z in plain Float32
    gi = xs * r
    tr = 0.5f0 * fma(gi, gi, -(gr * gr))                # 1 / (2 z^2) = -(i / z)^2 / 2
    ti = -(gr * gi)
    sr = 0.0f0
    si = 0.0f0
    for k in FADDEEVA_W32_ASYMPTOTIC_TERMS:-1:1
        c = Float32(2k - 1)
        ctr = c * tr                                    # each s an fma's result: `1 + s` holds no product to contract
        cti = c * ti
        ar = 1.0f0 + sr
        sr, si = fma(ctr, ar, -(cti * si)), fma(ctr, si, cti * ar)
    end
    return wrh + (wrl + fma(wrh, sr, -(wih * si))), wih + (wil + fma(wrh, si, wih * sr))
end

@inline function faddeeva_w_upper_reim(zr::Float32, zi::Float32)
    ax = abs(zr)
    fma(ax, ax, zi * zi) >= FADDEEVA_W32_ASYMPTOTIC_R2 && return _faddeeva_w32_asymptotic(zr, zi)
    return _faddeeva_w32_weideman(zr, zi)
end

# The Maclaurin series of w near the origin (unit W of the rounding simplification batch's fourth session, 2026-12-13;
# review lead RV3-1): w = sum_{n>=0} c_n (iz)^n, c_n = 1 / Gamma(n/2 + 1), written as w = 1 + u, u = iz q,
# q = c_1 + c_2 (iz) + ... + c_N (iz)^(N-1) by fused Horner steps, Re u = Re(iz) Re q - Im(iz) Im q formed by one fma
# before the one rounding of 1 + Re u: the O(1) term enters once, at the end, so the result is within the rounding of
# 1 + u plus u's own error (a few eps of |u| ~ 1.13 |z|, more toward |z| = 1 on the imaginary axis, where the series
# alternates). At |z| < 1 with N = 39 (its first omitted term below 2^-60 there): at most 0.25 eps of |w| below
# |z| = 0.01, 0.42 below 0.2, 0.80 below 0.5, 1.44 below 0.8 (2.21 on a denser grid), 2.45 below 0.95 and 3.15 below 1
# (3.54 at |z| = 0.98 on the session reviewer's grid, review lead RV3-16),
# every angle of the upper half plane, where Weideman's N = 40 form read 4.3 to 5.6; 49 ns a host call against
# Weideman's 62
# (docs/history/simplification_batch_s4_2026_12_13_evidence/W/out/w_origin.out, w_series_check.out). The radius 1, not
# 0.5 (measured: a 1 mm strong beam at eta 0.005, kbb 1e-4, its reader's particles handing w |z| up to 0.9, read 1725 /
# 1381 / 577 ulps of py's scale at radii 0.5 / 0.75 / 1, W/out/w_r0_rows.out); beyond 1 the series' alternation on the
# imaginary axis costs more than Weideman's rounding. The coefficients come from the recurrence c_0 = 1,
# c_1 = 2/sqrt(pi), c_n = c_{n-2} / (n/2) in 256 bits, rounded once (`_faddeeva_series_coefficients`, the one source;
# the suite holds the tuple to the closed forms of 1/Gamma). Every product feeding an add is an fma's operand or addend,
# so the device rounds as the host (the PTX backend has nothing to contract). Its price on the device (RTX 4500 Ada,
# Float64 strong-beam kick, 1e6 particles, W/out/w_cost_series.out): where a warp's particles straddle |z| = 1 it
# evaluates both forms, so unit F6's elliptic beam (110 x 12 um) costs 4.4 to 4.6 ns per particle per slice against 3.15
# with Weideman's form near the origin; nearly round beams 6.4 / 7.3 against 6.3 / 6.7 (eta 0.001 / 0.01), a wide beam
# whose particles all take the series 3.0 against 3.3.
const FADDEEVA_W64_SERIES_N = 39
const FADDEEVA_W64_SERIES_R2 = 1.0
function _faddeeva_series_coefficients(N::Integer)
    setprecision(BigFloat, 256) do
        c = Vector{BigFloat}(undef, N + 1)              # c[n + 1] = 1 / Gamma(n/2 + 1)
        c[1] = 1
        c[2] = 2 / sqrt(BigFloat(pi))
        for n in 2:N
            c[n + 1] = c[n - 1] / (BigFloat(n) / 2)
        end
        Tuple(Float64.(reverse(c[2:end])))              # c_N, ..., c_1: highest degree first
    end
end
const FADDEEVA_W64_SERIES_COEFFS = _faddeeva_series_coefficients(FADDEEVA_W64_SERIES_N)
@inline function _faddeeva_w_series_reim(zr::T, zi::T) where {T<:Real}
    ar = -zi                                            # iz = -zi + i zr
    ai = zr
    # from zero over the whole tuple (the first step gives c_N exactly): `Base.tail` of a 39-tuple is a dynamic call in
    # device code (GPUCompiler's InvalidIRError, `argtail`), as a tuple loop is not
    qr = zero(T)
    qi = zero(T)
    for c in FADDEEVA_W64_SERIES_COEFFS
        qr, qi = fma(qr, ar, fma(-qi, ai, T(c))), fma(qr, ai, qi * ar)
    end
    t = qi * ai
    return one(T) + fma(qr, ar, -t), fma(qr, ai, qi * ar)
end

# Johnson's continued fraction for w(z), y >= 0, with one level more than his fit of the number of
# terms. His fit, nu = floor(3.9 + 11.398 / (0.08254 x + 0.1421 y + 0.2023)) and nu - 1 levels, is
# sized for about 1e-13 relative: in exact arithmetic it is one level short of a truncation below
# eps(Float64)/4 at 10 <= |z| < 160 (up to 45% of a dense grid's points there, at every angle) and
# enough elsewhere, and in Float64 it read up to 23.5 eps on |z| in [5, 3e4) and 32.0 on a dense grid
# of the zone (second review pass of the rounding simplification batch's third session, lead RV2-1);
# with nu + 1 at most 1.95 eps on the fraction's whole region (one level more again changes nothing),
# at 1.7 ns more a host call in the zone (24.5 -> 26.2 ns) and 4% more on a nearly round Float64 CUDA
# kick whose particles feed the fraction (unit W of the fourth session, 2026-12-13,
# docs/history/simplification_batch_s4_2026_12_13_evidence/W/out/w_cf_terms.out, w_cost_base.out).
# Its two shortcuts, w = i z / (sqrt(pi) (z^2 - 1/2)) (relative truncation about 1/(2 |z|^4)) and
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
            isinf(x) && isinf(y) && return zero(T), zero(T)   # w's limit, as the Float32 path's (Inf / Inf below: NaN)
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
    nu = floor(c0 + c1 / (c2 * x + c3 * y + c4)) + one(T)     # Johnson's fit, one level more (above)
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

Return the Faddeeva function `w(z)` by [`faddeeva_w_approx_reim`](@ref) (in
Float64 the Maclaurin series at `|z| < 1`, the N = 40 Weideman form and
Johnson's continued fraction, in Float32 the N = 22 form and the asymptotic
series in double-word Float32), a
complex-argument wrapper; for a `Float32` or `Float64` argument the same value as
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
