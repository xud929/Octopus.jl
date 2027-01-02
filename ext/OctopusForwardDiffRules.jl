# Shared ForwardDiff derivative rules for Octopus — included by BOTH the
# OctopusForwardDiffExt package extension (package mode) and the script-mode
# activation at the bottom of src/Octopus.jl. Inside the Octopus module the
# name `Octopus` is the module itself, so the qualified names below resolve
# identically on both routes, and one shared file means neither route can
# drift from the other (the overwrite/drift trap of audit part 6 §8.7).
#
# Why these exist (2026-08-05 audit open-queue, U7-1): the elliptical (η≠0)
# Bassetti-Erskine kick was un-differentiable — the near-round precision
# calibration rejected dual number types outright, and the exact CPU Faddeeva
# route has no dual method in SpecialFunctions. The remaining near-round and
# Weideman arithmetic is dual-generic on its own.

# Precision calibration passes through to the dual's VALUE type: taking a
# derivative does not change which floating-point grid the evaluation runs
# on, so the calibrated factor is the value type's.
Octopus._near_round_conditioning_factor(::Type{ForwardDiff.Dual{T,V,N}}) where {T,V,N} =
    Octopus._near_round_conditioning_factor(V)

# Holomorphic chain rule for the Faddeeva function. The primal is evaluated once at the dual's
# value (`Octopus.faddeeva_w`, the function whose value the dual carries); the complex derivative
# w'(z) (`_faddeeva_dw`) is distributed over the partials of the real and imaginary parts.
function Octopus.faddeeva_w(z::Complex{ForwardDiff.Dual{T,V,N}}) where {T,V,N}
    zv = Complex(ForwardDiff.value(real(z)), ForwardDiff.value(imag(z)))
    w = Octopus.faddeeva_w(zv)
    dw = _faddeeva_dw(zv, w)
    pr = ForwardDiff.partials(real(z))
    pim = ForwardDiff.partials(imag(z))
    rep = ForwardDiff.Partials(ntuple(k -> real(dw) * pr[k] - imag(dw) * pim[k], Val(N)))
    imp = ForwardDiff.Partials(ntuple(k -> imag(dw) * pr[k] + real(dw) * pim[k], Val(N)))
    return Complex(ForwardDiff.Dual{T}(real(w), rep), ForwardDiff.Dual{T}(imag(w), imp))
end

# w'(z) without the cancellation of w' = -2 z w + 2i/sqrt(pi) (the second review pass's lead RV2-2,
# unit S of the simplification batch's fourth session, 2026-12-13). The identity cancels as |z| grows
# (w -> i/(sqrt(pi) z), so -2 z w and 2i/sqrt(pi) agree to 1/(2 z^2)) and amplifies w's own error by
# about 2 |z|^2: on a first-quadrant grid it read 35 to 280 eps of Float64 at |z| 2 to 7 and 2.2e5 at
# |z| 30 to 100 (`docs/history/simplification_batch_s4_2026_12_13_evidence/S/out/s_dw_options_*.out`).
# The identity is kept where it is accurate, |z| < 1 (its error there at most 6.7 eps, the cancellation
# small; near the origin it is the constant 2i/sqrt(pi) to within 0.5 eps, which the kick's Jacobian at
# small amplitude reads: with the forms below everywhere it read 2 to 3 times the base's at eta >= 0.2,
# `S/out/s_dw_jacobian_ab_Float64.out`, r0 = 0 against r0 = 1). Formed elsewhere, in the upper half plane,
# from forms of w' itself:
# - |z|^2 >= R2 (45 in Float64, 25 in Float32; there the series' smallest term and the Stokes term it
#   omits, 2 sqrt(pi) |z|^3 e^{-|z|^2} of w', are below an eps): the asymptotic series of w',
#   -(i/(sqrt(pi) z^2)) sum_m (2m+1)!! (2 z^2)^-m, summed until a term is below eps/8 (the sum is within
#   2 % of 1 there) or grows;
# - between: the derivative of Weideman's rational form at N = 48 (its coefficients `_DW_WEIDEMAN`, from
#   `Octopus._faddeeva_weideman_coefficients`, the generator the primal's N = 40 tuple was printed
#   from, evaluated once at load): the N = 40 form's derivative reads up to 31 eps there (its
#   truncation), N = 48 at most 7.
# Below the real axis, the reflection's own derivative, w'(z) = w'(-z) - 4 z exp(-z^2). A plain Float32
# argument is formed in Float64 and rounded (within 0.5 eps of Float32; the ForwardDiff rule runs on the
# host); a nested dual (a second derivative) is formed in its own type, the forms above differentiated
# again; any other value type (a BigFloat reference's dual) keeps the identity, whose cancellation is
# far below its precision. Outside |z| < 1 the derivative does not read the primal (its continued
# fraction, its term counts): it is w's derivative, not the approximant's. Measured
# (`S/out/s_dw_rule_after_*.out` against `_base_*`, and the third review pass's wider grid, lead RV3-11,
# `RV3/out/rv3_dual_rule_S_preview.out`): in the upper half plane at most 8.6 eps of Float64 and 0.50 of
# Float32 from the 256-bit w' for |z| from 1e-3 to 1e4 (the identity alone 2.6e8 and 1.9e8), the worst on
# the |z| = 1 seam (8.6 at (0.342, 0.9397), just outside it, where the N = 48 derivative takes over; 7.6 at
# (0, 0.794), just inside, the identity); second derivatives at most 20.4 eps of Float64 (the same seam
# point) and 8.8 of Float32 (2.0e16 on the base); the kick's Jacobian on RV2's grid at or below the base's
# at every eta (eta 0.001: 8.3e4 -> 1.0e4 eps of Float64, the rest the kick's own); below the real axis
# the exp's own conditioning, as the primal's.
const _DW_WEIDEMAN = Octopus._faddeeva_weideman_coefficients(48)
_dw_asymptotic_r2(::Type{Float64}) = 45.0
_dw_asymptotic_r2(::Type{Float32}) = 25.0f0

_faddeeva_dw_identity(z::Complex{S}, w) where {S} = -2 * z * w + Complex(zero(S), 2 / sqrt(S(pi)))
_dw_abs2(z) = Octopus._primal(real(z))^2 + Octopus._primal(imag(z))^2

function _faddeeva_dw(z::Complex{S}, w) where {S}
    P = typeof(Octopus._primal(zero(S)))
    (P <: Union{Float32,Float64} && _dw_abs2(z) >= 1) || return _faddeeva_dw_identity(z, w)
    return _faddeeva_dw_formed(z, P)
end
function _faddeeva_dw(z::Complex{Float32}, w)
    z64 = Complex{Float64}(z)
    _dw_abs2(z64) >= 1 || return Complex{Float32}(_faddeeva_dw_identity(z64, Octopus.faddeeva_w(z64)))
    return Complex{Float32}(_faddeeva_dw_formed(z64, Float64))
end

function _faddeeva_dw_formed(z::Complex{S}, ::Type{P}) where {S,P}
    zr, zi = reim(z)
    Octopus._primal(zi) < 0 || return _faddeeva_dw_upper(z, P)
    er, ei = Octopus._cexp_reim(zi * zi - zr * zr, -2 * zr * zi)
    return _faddeeva_dw_upper(-z, P) - 4 * z * Complex(er, ei)
end

function _faddeeva_dw_upper(z::Complex{S}, ::Type{P}) where {S,P}
    zr, zi = reim(z)
    ispi = S(Octopus.FADDEEVA_WEIDEMAN_INVSQRTPI)
    if Octopus._primal(zr)^2 + Octopus._primal(zi)^2 >= _dw_asymptotic_r2(P)
        t = inv(2 * z * z)
        s = one(Complex{S})
        term = s
        last = P(Inf)
        for m in 1:64
            term *= (2m + 1) * t
            a = abs(Complex(Octopus._primal(real(term)), Octopus._primal(imag(term))))
            (a < eps(P) / 8 || a > last) && break
            s += term
            last = a
        end
        return Complex(zero(S), -ispi) / (z * z) * s
    end
    coeffs, L0 = _DW_WEIDEMAN
    L = S(P(L0))
    den = L - im * z
    Z = (L + im * z) / den
    p = zero(Complex{S})
    dp = zero(Complex{S})
    for c in coeffs
        dp = dp * Z + p
        p = p * Z + S(P(c))
    end
    return 4im * L * dp / den^4 + 4im * p / den^3 + im * ispi / den^2
end

# The ForwardDiff route of the one-turn-matrix helper (design note
# docs/design/twiss_dispersion_analysis.md, "Input boundary" item 3). Core
# owns the tag `ForwardDiffLinearization` and a fallback on the abstract
# method type that throws a directed error; this ADDS the method on the tag,
# it never redefines a core method. Both load routes include this file, so
# package mode and script mode share one implementation.
function Octopus._linearize(::Octopus.ForwardDiffLinearization, f, point::NTuple{6,Float64})
    g = u -> collect(Octopus._six_coordinates(f(u...), "under ForwardDiff"))
    return ForwardDiff.jacobian(g, collect(point))
end

# The relabelling guard's LEAF predicate for this route: one value or one type
# is ForwardDiff's perturbation number when it is a dual. Core's
# `_involves_method_number` walks containers and type parameters
# (Vector{Dual}, Tuple{Dual,...}) and calls this leaf, so only an error whose
# argument types involve a dual number is attributed to ForwardDiff.
Octopus._is_method_number(::Octopus.ForwardDiffLinearization, x) =
    x isa ForwardDiff.Dual || (x isa Type && x <: ForwardDiff.Dual)

# A compile decision's primal (`Octopus._primal`, fix unit FXR of plan step 9b, the
# review's lead R1-1): the drift-kick route (`_dk_route`) decides in Float64 on the
# primal value, so a dual element takes the route its value takes; nested duals
# (a second derivative) unwrap to the innermost value.
Octopus._primal(x::ForwardDiff.Dual) = Octopus._primal(ForwardDiff.value(x))

# The energies of a cavity reference chain (`Octopus._validate_reference_chain` at
# compile, `Octopus._check_next_link` on each live turn). Equal values with
# different partials part after one step along the seed, which the numeric
# check refuses. Compare every component of a nested dual, in Float64.
Octopus._chain_number(x::ForwardDiff.Dual{T}) where {T} =
    ForwardDiff.Dual{T}(Octopus._chain_number(ForwardDiff.value(x)),
                        ForwardDiff.Partials(map(Octopus._chain_number, ForwardDiff.partials(x).values)))

# The size of every component. Sums and products of sizes bound the same
# sums and products of the numbers. The cosine and its derivatives are at most
# one, so the exponential of a zero-valued size bounds them too. The
# derivatives of 1/m have the sizes of those of 1/(m - |dm|).
_fd_size(x::ForwardDiff.Dual{T}) where {T} =
    ForwardDiff.Dual{T}(_fd_size(ForwardDiff.value(x)), ForwardDiff.Partials(map(_fd_size, ForwardDiff.partials(x).values)))
_fd_size(x) = abs(Float64(x))
Octopus._chain_size(gamma::ForwardDiff.Dual, ::Nothing, mc2) = _fd_size(gamma)
function Octopus._chain_size(::ForwardDiff.Dual, e0, mc2)
    m = _fd_size(mc2)
    return _fd_size(e0) / (2 * Octopus._primal(m) - m)
end
function Octopus._chain_gain(strength::D, phase::D, beta0::D, gamma0::D) where {D<:ForwardDiff.Dual}
    s, p, b, g = map(_fd_size, (strength, phase, beta0, gamma0))
    return g * s * b * exp(p - Octopus._primal(p))
end
Octopus._chain_larger(a::Real, b::Real) = _fd_larger(promote(a, b)...)
_fd_larger(a::D, b::D) where {T,D<:ForwardDiff.Dual{T}} =
    ForwardDiff.Dual{T}(_fd_larger(ForwardDiff.value(a), ForwardDiff.value(b)),
                        ForwardDiff.Partials(map(_fd_larger, ForwardDiff.partials(a).values, ForwardDiff.partials(b).values)))
_fd_larger(a, b) = max(a, b)

# Judge every partial, at every level. The values have their own check. A
# partial agrees at the tolerance of the values, relative to the two partials
# themselves. The size of the terms behind them excuses roundoff alone. Held to
# that tolerance, a large cancelled seed upstream would hide a real derivative.
_fd_partials_within(d::ForwardDiff.Dual, allowed::ForwardDiff.Dual) =
    _fd_partials_within(ForwardDiff.value(d), ForwardDiff.value(allowed)) &&
    all(map(_fd_within, ForwardDiff.partials(d).values, ForwardDiff.partials(allowed).values))
_fd_partials_within(d, allowed) = true
_fd_within(d::ForwardDiff.Dual, allowed::ForwardDiff.Dual) =
    _fd_within(ForwardDiff.value(d), ForwardDiff.value(allowed)) && _fd_partials_within(d, allowed)
_fd_within(d, allowed) = isfinite(allowed) && abs(d) <= allowed
function _fd_energies_agree(gamma, exit, declared, carried, a, b)
    near, far = _fd_size(gamma), _fd_size(exit)
    allowed = Octopus._cavity_reference_rtol(a, b) * (near + far) +
        Octopus._CHAIN_ROUNDOFF * max(a, b) * (something(declared, near) + something(carried, far))
    return _fd_partials_within(promote(gamma - exit, allowed)...)
end
Octopus._chain_derivatives_agree(gamma::ForwardDiff.Dual, exit, rest...) = _fd_energies_agree(gamma, exit, rest...)
Octopus._chain_derivatives_agree(gamma, exit::ForwardDiff.Dual, rest...) = _fd_energies_agree(gamma, exit, rest...)
Octopus._chain_derivatives_agree(gamma::ForwardDiff.Dual, exit::ForwardDiff.Dual, rest...) =
    _fd_energies_agree(gamma, exit, rest...)
Octopus._chain_active(x::ForwardDiff.Dual) =
    !all(_fd_all_zero, ForwardDiff.partials(x)) || Octopus._chain_active(ForwardDiff.value(x))

# The working type of a design formed at compile (`Octopus._design_wide`, plan step 9d unit
# SD): the dual of its widened value type (256-bit BigFloat for Float32 and Float64,
# recursively for a nested dual), rounded once, value and each partial. Since fix unit FX2 a
# dual's design is formed so only where its cheaper partials die (`_formed_design` below).
Octopus._design_wide(::Type{ForwardDiff.Dual{T,V,N}}) where {T,V,N} =
    ForwardDiff.Dual{T,Octopus._design_wide(V),N}
Octopus._design_round(::Type{ForwardDiff.Dual{T,V,N}}, x::ForwardDiff.Dual{T}) where {T,V,N} =
    ForwardDiff.Dual{T}(Octopus._design_round(V, ForwardDiff.value(x)),
                        ForwardDiff.Partials(ntuple(k -> Octopus._design_round(V, ForwardDiff.partials(x)[k]), Val(N))))

# A dual element's design (fix unit FX2): its VALUE is the memoized design of its primal
# (`Octopus._formed_design` in the innermost value type, so a parameter derivative's design
# has the Float64 element's value to the bit, and a derivative at a point the primal already
# compiled reads it back), its PARTIALS those of a cheaper formation (`Octopus._design_partials`:
# `_ExactForms` in the dual type for the exact bend, the dual of 128-bit BigFloat for the
# drift-kick body), every partial of a nested dual included. A dual of a BigFloat element forms
# its design in its own type with the kernel's forms, as before; where the cheaper formation's
# design particle dies and the primal's does not (a step at the edge of `|px| < 1`), the whole
# design is formed in the widened dual (`Octopus._formed_design_wide`).
function Octopus._formed_design(::Type{D}, f, args::Tuple) where {D<:ForwardDiff.Dual}
    P = typeof(Octopus._primal(zero(D)))
    Octopus._design_wide(P) === P &&
        return f(Octopus._KernelForms(), map(a -> Octopus._design_convert(D, a), args)...)
    value = Octopus._formed_design(P, f, Octopus._design_primal(args))
    value === nothing && return nothing
    partials = Octopus._design_partials(D, f, args)
    partials === nothing && return Octopus._formed_design_wide(D, f, args)
    return Octopus._design_with_value(partials, value)
end
Octopus._design_with_value(x::ForwardDiff.Dual{T}, v) where {T} =
    ForwardDiff.Dual{T}(Octopus._design_with_value(ForwardDiff.value(x), v), ForwardDiff.partials(x))

# A series of `_ExactForms` stops once its terms no longer move the sum (`Octopus._series_settled`):
# for a dual, once they move neither its value nor any partial (a partial that is zero in both
# the sum and the term, a direction the series does not depend on, counts as settled), nested
# duals component by component.
_fd_all_zero(x::ForwardDiff.Dual) = _fd_all_zero(ForwardDiff.value(x)) && all(_fd_all_zero, ForwardDiff.partials(x).values)
_fd_all_zero(x) = iszero(x)
function Octopus._series_settled(nxt::ForwardDiff.Dual{T,V,N}, acc::ForwardDiff.Dual{T,V,N},
                                 t::ForwardDiff.Dual{T,V,N}) where {T,V,N}
    Octopus._series_settled(ForwardDiff.value(nxt), ForwardDiff.value(acc), ForwardDiff.value(t)) || return false
    pn, pa, pt = ForwardDiff.partials(nxt), ForwardDiff.partials(acc), ForwardDiff.partials(t)
    return all(k -> (_fd_all_zero(pa[k]) && _fd_all_zero(pt[k])) || Octopus._series_settled(pn[k], pa[k], pt[k]), 1:N)
end

# The Float64 survey may unwrap a promoted constant, but dropping an
# active length would lose derivatives of the arc and the RF slip share.
# Check every partial and recurse on the value for nested duals.
function Octopus._survey_length(L::ForwardDiff.Dual)
    all(_fd_all_zero, ForwardDiff.partials(L)) || throw(ArgumentError(
        "the line survey requires a fixed L. Differentiate the field at fixed length."))
    return Octopus._survey_length(ForwardDiff.value(L))
end
