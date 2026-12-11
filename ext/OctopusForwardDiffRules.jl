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

# Holomorphic chain rule for the Faddeeva function: w′(z) = −2·z·w(z) + 2i/√π.
# The primal is evaluated once at the dual's value; the complex derivative is
# distributed over the partials of the real and imaginary parts.
function Octopus.faddeeva_w(z::Complex{ForwardDiff.Dual{T,V,N}}) where {T,V,N}
    zv = Complex(ForwardDiff.value(real(z)), ForwardDiff.value(imag(z)))
    w = Octopus.faddeeva_w(zv)
    dw = -2 * zv * w + Complex(zero(V), 2 / sqrt(V(pi)))
    pr = ForwardDiff.partials(real(z))
    pim = ForwardDiff.partials(imag(z))
    rep = ForwardDiff.Partials(ntuple(k -> real(dw) * pr[k] - imag(dw) * pim[k], Val(N)))
    imp = ForwardDiff.Partials(ntuple(k -> imag(dw) * pr[k] + real(dw) * pim[k], Val(N)))
    return Complex(ForwardDiff.Dual{T}(real(w), rep), ForwardDiff.Dual{T}(imag(w), imp))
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
