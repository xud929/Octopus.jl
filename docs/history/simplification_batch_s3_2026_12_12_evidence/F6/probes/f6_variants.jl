# Unit F6 (rounding simplification batch, third session, 2026-12-12), PROBE ONLY: the Float32 Faddeeva variants and
# the kick decompositions the F6 probes install by @eval over src/'s methods. Include from a probe, then call
# `f6_install!(name)` at TOP LEVEL (a method defined inside a running top-level `for` is invisible to it: the loop
# runs in the world age it started in, docs/experiences.md), before anything is tracked.
#
# Variants of the Float32 w(z) (both backends, the host through `faddeeva_w` and the kernel through
# `faddeeva_w_upper_reim`):
#   src      src/ as it stands (Float32 evaluated in Float64 and rounded, the two Float32 methods);
#   native   src/'s generic body evaluated in Float32 (the two Float32 methods deleted; on a tree whose Float32
#            method is F6's, `cand:f6_native` installs the N = 40 body in Float32 instead);
#   wide     the base's Float32 methods: the Float64 evaluation rounded (on F6's tree, the base's behaviour);
#   cand:<f> a candidate of f6_candidates.jl, `<f>(zr::Float32, zi::Float32)` for Im z >= 0, installed as the
#            Float32 `faddeeva_w_upper_reim` and, through the reflection, `faddeeva_w_approx_reim`.
# Kick decompositions (the host's elliptic kick `_elliptic_gaussian_kick_principal` for Float32 arguments; the near-axis
# series branch and its decision unchanged, in Float32):
#   kick64          the Faddeeva branch's arguments, w, the difference and the prefactors in Float64, rounded once;
#   kick64_wnative  as kick64, but w evaluated in Float32 (native) at the arguments rounded to Float32;
#   kick64_zround   as kick64, but w evaluated in Float64 at the arguments rounded to Float32;
#   kick32_wnative64z  the kick in Float32 except w: native Float32 w at the arguments computed in Float64 and rounded.
using Octopus
const O = Octopus

function f6_drop_float32_methods!()
    for f in (O.faddeeva_w_upper_reim, O.faddeeva_w_approx_reim), m in collect(methods(f))
        m.sig == Tuple{typeof(f),Float32,Float32} && Base.delete_method(m)
    end
end

"""The generic body of src/'s `faddeeva_w_upper_reim` evaluated in Float32 (the native form), callable whatever
method the Float32 signature holds."""
@inline function f6_native(zr::Float32, zi::Float32)
    x = abs(zr); y = zi
    T = Float32
    if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
        return O._faddeeva_w_cf_reim(zr, y)
    end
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

"""The src/ Float64 evaluation of a Float32 argument, rounded (src/'s Float32 method's body)."""
@inline f6_wide(zr::Float32, zi::Float32) = map(Float32, O.faddeeva_w_upper_reim(Float64(zr), Float64(zi)))

function f6_install_w!(f)
    @eval O @inline faddeeva_w_upper_reim(zr::Float32, zi::Float32) = $(f)(zr, zi)
    @eval O @inline function faddeeva_w_approx_reim(zr::Float32, zi::Float32)
        if zi < zero(Float32)
            wr, wi = faddeeva_w_upper_reim(-zr, -zi)
            er, ei = _cexp_reim(-zr * zr + zi * zi, -2 * zr * zi)
            return 2 * er - wr, 2 * ei - wi
        end
        return faddeeva_w_upper_reim(zr, zi)
    end
    return nothing
end

# The host's elliptic kick for Float32, its Faddeeva branch in a chosen mix of precisions (`mode`).
@inline function f6_kick_mixed(sig1::Float32, sig2::Float32, x::Float32, y::Float32, mode::Symbol)
    T = Float32
    v = (sig1 * sig1 + sig2 * sig2) / 2
    eta = (sig1 * sig1 - sig2 * sig2) / (2 * v)
    if O._use_elliptic_near_axis(sig1, sig2, x, y, eta)
        Kx, Ky, _, _ = O._elliptic_gaussian_near_axis_response(zero(sig1), sig1, sig2, x, y)
        return Kx, Ky
    end
    negx = x < 0; negy = y < 0
    x = abs(x); y = abs(y)
    if mode === :kick32_wnative64z
        s1, s2, X, Y = Float64(sig1), Float64(sig2), Float64(x), Float64(y)
        den = sqrt(2.0) * sqrt(s1 * s1 - s2 * s2)
        w1r, w1i = f6_native(Float32(X / den), Float32(Y / den))
        w2r, w2i = f6_native(Float32(s2 / s1 * X / den), Float32(s1 / s2 * Y / den))
        denominator = T(O.SQRT2) * sqrt(sig1 * sig1 - sig2 * sig2)
        A = T(2) * T(O.SQRTPI) / denominator
        B = exp(-x * x / (2 * sig1 * sig1) - y * y / (2 * sig2 * sig2))
        Kx = A * (w1i - B * w2i); Ky = A * (w1r - B * w2r)
        return negx ? -Kx : Kx, negy ? -Ky : Ky
    end
    s1, s2, X, Y = Float64(sig1), Float64(sig2), Float64(x), Float64(y)
    den = sqrt(2.0) * sqrt(s1 * s1 - s2 * s2)
    z1r, z1i = X / den, Y / den
    z2r, z2i = s2 / s1 * X / den, s1 / s2 * Y / den
    if mode === :kick64
        w1r, w1i = O.faddeeva_w_upper_reim(z1r, z1i)
        w2r, w2i = O.faddeeva_w_upper_reim(z2r, z2i)
    elseif mode === :kick64_wnative
        a, b = f6_native(Float32(z1r), Float32(z1i)); w1r, w1i = Float64(a), Float64(b)
        a, b = f6_native(Float32(z2r), Float32(z2i)); w2r, w2i = Float64(a), Float64(b)
    elseif mode === :kick64_zround
        w1r, w1i = O.faddeeva_w_upper_reim(Float64(Float32(z1r)), Float64(Float32(z1i)))
        w2r, w2i = O.faddeeva_w_upper_reim(Float64(Float32(z2r)), Float64(Float32(z2i)))
    else
        error("f6_kick_mixed: unknown mode $(mode)")
    end
    A = 2 * sqrt(pi) / den
    B = exp(-X * X / (2 * s1 * s1) - Y * Y / (2 * s2 * s2))
    Kx = T(A * (w1i - B * w2i)); Ky = T(A * (w1r - B * w2r))
    return negx ? -Kx : Kx, negy ? -Ky : Ky
end

function f6_install!(name::AbstractString)
    if name == "src"
        return nothing
    elseif name == "native"
        f6_drop_float32_methods!()
    elseif name == "wide"
        f6_install_w!(:(Main.f6_wide))
    elseif startswith(name, "cand:")
        f = Symbol(name[6:end])
        isdefined(Main, f) || error("f6_install!: no candidate $(f) (include f6_candidates.jl first)")
        f6_install_w!(:(Main.$(f)))
    elseif name in ("kick64", "kick64_wnative", "kick64_zround", "kick32_wnative64z")
        mode = QuoteNode(Symbol(name))
        @eval O @inline _elliptic_gaussian_kick_principal(sig1::Float32, sig2::Float32, x::Float32, y::Float32) =
            Main.f6_kick_mixed(sig1, sig2, x, y, $(mode))
    else
        error("f6_install!: unknown variant $(name)")
    end
    return nothing
end
