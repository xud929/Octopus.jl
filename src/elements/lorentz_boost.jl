export LorentzBoostSpec, RevLorentzBoostSpec, LorentzBoost, RevLorentzBoost

abstract type LorentzBoostSpec{T} end
abstract type RevLorentzBoostSpec{T} end

# Raw flexible specs inherit the same method default as the friendly
# constructors, so metadata-driven and direct ElementSpec construction agree.
default_method(::Type{ElementSpec{:lorentz_boost}}) = NonSymplectic6DMap()
default_method(::Type{ElementSpec{:rev_lorentz_boost}}) = NonSymplectic6DMap()

"""
    LorentzBoostSpec(angle; tracking_method=NonSymplectic6DMap(), kwargs...)
    LorentzBoostSpec{T}(angle; kwargs...)

Create an `ElementSpec{:lorentz_boost}` for a zero-length Lorentz boost
coordinate transformation. `angle` is in radians. Extra keyword arguments are
stored as descriptive spec metadata.

Numeric type: the untyped form compiles in `numeric_type(spec)`, the promotion
of the stored parameters over a `Float64` floor, so a `Float32` angle gives a
`Float64` boost and a dual or complex angle widens it (until 2026-10-16 the
boost's type followed `typeof(float(angle))` alone, the crab cavity's old rule,
so a `Float32` angle made a `Float32` boost silently); `LorentzBoostSpec{Float32}`
is the Float32 boost, the typed form every kind has (one precision rule, owner
decision 2026-10-16). A beam whose element type differs from the boost's is
refused by name when a task compiles the line. `angle` may be a knob expression
(design D10): it is stored as given and resolves at compile.
"""
function LorentzBoostSpec(angle::Union{Number,AbstractKnobExpression}; numeric_type=nothing, tracking_method=NonSymplectic6DMap(), kwargs...)
    # A positional convenience: `angle` given twice is refused by name (stage 1).
    _refuse_positional_duplicate("LorentzBoostSpec", :angle, kwargs)
    numeric_type === nothing ||
        return LorentzBoostSpec{numeric_type}(angle; tracking_method=tracking_method, kwargs...)
    return ElementSpec{:lorentz_boost}(_spec_params(; angle=_float_or_expression(angle), tracking_method=tracking_method, kwargs...))
end
function (::Type{LorentzBoostSpec{T}})(angle::Union{Number,AbstractKnobExpression}; tracking_method=NonSymplectic6DMap(), kwargs...) where {T}
    _refuse_positional_duplicate("LorentzBoostSpec{$(T)}", :angle, kwargs)
    return ElementSpec{:lorentz_boost}(_typed_spec_params(T; angle=_float_or_expression(angle), tracking_method=tracking_method, kwargs...))
end

# Keyword form: reflection builds every kind by keyword alone, and a spec
# rebuilt from `parameter_schema` must round trip — this kind's probe
# baseline threw as a silent skip until the parameter contract learned to
# report broken kinds (2026-08-05 audit, U3-7).
LorentzBoostSpec(; angle, kwargs...) = LorentzBoostSpec(angle; kwargs...)
(::Type{LorentzBoostSpec{T}})(; angle, kwargs...) where {T} = LorentzBoostSpec{T}(angle; kwargs...)

"""
    RevLorentzBoostSpec(angle; tracking_method=NonSymplectic6DMap(), kwargs...)
    RevLorentzBoostSpec{T}(angle; kwargs...)

Create an `ElementSpec{:rev_lorentz_boost}` for the reverse zero-length Lorentz
boost coordinate transformation. `angle` is in radians. Extra keyword arguments
are stored as descriptive spec metadata. Numeric type as for `LorentzBoostSpec`:
the untyped form compiles in `numeric_type(spec)` (a `Float64` floor),
`RevLorentzBoostSpec{Float32}` is the Float32 boost.
"""
function RevLorentzBoostSpec(angle::Union{Number,AbstractKnobExpression}; numeric_type=nothing, tracking_method=NonSymplectic6DMap(), kwargs...)
    # A positional convenience: `angle` given twice is refused by name (stage 1).
    _refuse_positional_duplicate("RevLorentzBoostSpec", :angle, kwargs)
    numeric_type === nothing ||
        return RevLorentzBoostSpec{numeric_type}(angle; tracking_method=tracking_method, kwargs...)
    return ElementSpec{:rev_lorentz_boost}(_spec_params(; angle=_float_or_expression(angle), tracking_method=tracking_method, kwargs...))
end
function (::Type{RevLorentzBoostSpec{T}})(angle::Union{Number,AbstractKnobExpression}; tracking_method=NonSymplectic6DMap(), kwargs...) where {T}
    _refuse_positional_duplicate("RevLorentzBoostSpec{$(T)}", :angle, kwargs)
    return ElementSpec{:rev_lorentz_boost}(_typed_spec_params(T; angle=_float_or_expression(angle), tracking_method=tracking_method, kwargs...))
end

# Keyword form — same round-trip rule as LorentzBoostSpec above.
RevLorentzBoostSpec(; angle, kwargs...) = RevLorentzBoostSpec(angle; kwargs...)
(::Type{RevLorentzBoostSpec{T}})(; angle, kwargs...) where {T} = RevLorentzBoostSpec{T}(angle; kwargs...)

# `T<:Number` rather than `T<:AbstractFloat`: a dual number is `<:Real` and a
# truncated power series is `<:Number`, so the tighter bound refuses a parameter
# derivative outright. Float64 still satisfies it, so nothing else changes.
"""
    LorentzBoost(angle)

Runtime zero-length Lorentz boost coordinate transformation. This follows
Hirata's nonlinear six-dimensional crossing-angle transformation. In the
accelerator variables used here it is quasi-symplectic (Jacobian determinant
`sec(angle)^3`), not a canonical symplectic map by itself; the reverse map
restores the phase-space volume factor.
"""
struct LorentzBoost{M<:AbstractTrackingMethod,T<:Number} <: AbstractTrackOp
    method::M
    angle::T
    cos_ang::T
    sin_ang::T
    tan_ang::T
end

@element_spec begin
    kind = :lorentz_boost
    spec_type = ElementSpec{:lorentz_boost}
    friendly_constructor = LorentzBoostSpec
    runtime_type = LorentzBoost
    description = "Flexible zero-length Lorentz boost coordinate-transform specification."
    keywords = [:thin_element, :lorentz_boost, :coordinate_transform, :quasi_symplectic]
    tracking_methods = [NonSymplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [PlaceholderAnalysis]
    parameters = (
        angle=ParamMeta(type=Real, required=true, unit="rad", meaning="HALF the full crossing angle (the Hirata phi), in radians. Named half_crossing_angle in knob_control.jl, Knobs.jl and validation/crossing_luminosity_anchor.jl and crossing_angle in the two tracking examples -- the same quantity throughout, and its factor of two is the classic beam-beam error (2026-08-05_b audit, U16-10)"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=NonSymplectic6DMap(), meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,
    )
    example = LorentzBoostSpec(0.03)
    construction_help = "Friendly constructor: LorentzBoostSpec(angle; tracking_method=NonSymplectic6DMap(), kwargs...), where angle is in radians. Equivalent flexible form: ElementSpec{:lorentz_boost}(; angle=angle, tracking_method=tracking_method, kwargs...). This quasi-symplectic coordinate transform supports NonSymplectic6DMap only. Extra keyword arguments are stored as metadata. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form LorentzBoostSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

# `T<:Number` rather than `T<:AbstractFloat`: a dual number is `<:Real` and a
# truncated power series is `<:Number`, so the tighter bound refuses a parameter
# derivative outright. Float64 still satisfies it, so nothing else changes.
"""
    RevLorentzBoost(angle)

Runtime reverse zero-length Lorentz boost coordinate transformation. This
applies the exact inverse of Hirata's nonlinear crossing-angle map. Its
accelerator-coordinate Jacobian determinant is `cos(angle)^3`, so it is
likewise quasi-symplectic rather than canonical in isolation.
"""
struct RevLorentzBoost{M<:AbstractTrackingMethod,T<:Number} <: AbstractTrackOp
    method::M
    angle::T
    cos_ang::T
    sin_ang::T
    tan_ang::T
end

@element_spec begin
    kind = :rev_lorentz_boost
    spec_type = ElementSpec{:rev_lorentz_boost}
    friendly_constructor = RevLorentzBoostSpec
    runtime_type = RevLorentzBoost
    description = "Flexible reverse zero-length Lorentz boost coordinate-transform specification."
    keywords = [:thin_element, :reverse_lorentz_boost, :coordinate_transform, :quasi_symplectic]
    tracking_methods = [NonSymplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [PlaceholderAnalysis]
    parameters = (
        angle=ParamMeta(type=Real, required=true, unit="rad", meaning="HALF the full crossing angle, matching LorentzBoostSpec; see its `angle` for the naming note (U16-10)"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=NonSymplectic6DMap(), meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,
    )
    example = RevLorentzBoostSpec(0.03)
    construction_help = "Friendly constructor: RevLorentzBoostSpec(angle; tracking_method=NonSymplectic6DMap(), kwargs...), where angle is in radians. Equivalent flexible form: ElementSpec{:rev_lorentz_boost}(; angle=angle, tracking_method=tracking_method, kwargs...). This quasi-symplectic coordinate transform supports NonSymplectic6DMap only. Extra keyword arguments are stored as metadata. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form RevLorentzBoostSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

# The direct runtime forms promote the angle over a Float64 floor, as the crab
# cavity's direct form does (`_linear_map_eltype`); a compiled spec builds in
# `numeric_type(spec)`; the inverse keeps its boost's type.
LorentzBoost(angle::Number) = _lorentz_boost(LorentzBoost, _linear_map_eltype(angle), angle, NonSymplectic6DMap())
RevLorentzBoost(angle::Number) = _lorentz_boost(RevLorentzBoost, _linear_map_eltype(angle), angle, NonSymplectic6DMap())

LorentzBoost(spec::ElementSpec{:lorentz_boost}, method::AbstractTrackingMethod=tracking_method(spec)) =
    _lorentz_boost(LorentzBoost, numeric_type(spec), param(spec, :angle), method)
RevLorentzBoost(spec::ElementSpec{:rev_lorentz_boost}, method::AbstractTrackingMethod=tracking_method(spec)) =
    _lorentz_boost(RevLorentzBoost, numeric_type(spec), param(spec, :angle), method)

inverse_boost(boost::LorentzBoost{M,T}) where {M,T} = _lorentz_boost(RevLorentzBoost, T, boost.angle, boost.method)
inverse_boost(boost::RevLorentzBoost{M,T}) where {M,T} = _lorentz_boost(LorentzBoost, T, boost.angle, boost.method)

"""
    _boost_h(px, py, pz, ps)

The boosts' `h = (1 + pz) - ps`, Hirata's energy-like term, by the identity
`px^2 + py^2 = ((1 + pz) - ps)((1 + pz) + ps)` as
`(px^2 + py^2) / ((1 + pz) + ps)` (plan step 8, the third of the rounding-class
rewrites; unit I's identity, the exact drift's and the strong beam's exact
virtual drift's form since F-120). The difference of the two O(1) numbers kept
an absolute eps(1.0) on a quantity of order 1e-8, a relative error near 1e-8
that the boost multiplies by `sin(angle)` onto px: 1714 ulps of px's scale from
the boost's own 256-bit result at 0.03 rad on the point's beam in Float64, 2859
at 0.05 rad; in Float32, where `px^2 + py^2` is below eps(1f0), the difference
was zero, h was dropped altogether. A particle whose `ps` is not real is dead
(`_ps_or_dead`), as in the lattice family.
"""
@inline _boost_h(px, py, pz, ps) = (px * px + py * py) / ((one(pz) + pz) + ps)

@inline function track_particle(::NonSymplectic6DMap, boost::LorentzBoost, x0, px0, y0, py0, z0, pz0)
    ps0 = _ps_or_dead((one(pz0) + pz0)^2 - px0^2 - py0^2)
    h0 = _boost_h(px0, py0, pz0, ps0)

    py1 = py0 / boost.cos_ang
    h1 = h0 / (boost.cos_ang * boost.cos_ang)
    px1 = px0 / boost.cos_ang - h1 * boost.sin_ang
    pz1 = pz0 - px1 * boost.sin_ang
    ps1 = one(pz1) + pz1 - h1

    ds = x0 * boost.sin_ang
    x1 = x0 + z0 * boost.tan_ang + px1 / ps1 * ds
    y1 = y0 + py1 / ps1 * ds
    z1 = z0 / boost.cos_ang - h1 / ps1 * ds
    return x1, px1, y1, py1, z1, pz1
end

@inline (boost::LorentzBoost)(x0, px0, y0, py0, z0, pz0) =
    track_particle(boost.method, boost, x0, px0, y0, py0, z0, pz0)

# The regime edges of the boosts' cross-backend rounding classes (plan step 6,
# unit FX1; the review's lead R1-5; plan step 7, the owner's answer of
# 2026-12-07 to plan step 6's question 7): the half crossing angle, read as the
# kernel's own `sin_ang`, in two measured ranges, up to 0.03 rad (the largest in
# the registry and the examples, which use 12.5 and 15 mrad) and up to 0.05 rad
# (SuperKEKB's 41.5 mrad inside it). Measured on 10000 particles over 3 turns
# (the worst over every turn count 1..3 and every measured particle count):
# 2458.5 ulps of px's scale at 12.5 mrad, 5905.5 at 30 mrad; 6892.5 at 35,
# 7881 at 40, 8179 at 41.5, 8872 at 45, 9863.25 at 50 mrad; 11853.25 at 60
# mrad and 19926.5 at 0.1 rad, beyond the last edge -- the cancellation of
# `h0 = 1 + pz - ps`, growing with the angle that multiplies it. Since plan
# step 8 `h0` is `_boost_h`, the small-quantity form, and both boosts measure
# at most 2 ulps of scale in either precision at every row, the rows beyond
# 0.05 rad included; the two ranges stay as the owner set them.
const _ROUNDING_EDGE_BOOST = 0.03
const _ROUNDING_EDGE_BOOST_MAX = 0.05

# Cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl).
function _cross_backend_rounding(op::LorentzBoost)
    abs(real(op.sin_ang)) <= sin(_ROUNDING_EDGE_BOOST) &&
        return _rounding_class(bitwise=(:py,), ulp=(:x, :px, :y, :z, :pz), ulp_bound=4, ulp_bound_float32=4,
            turns=3, regime="a Lorentz boost at a half crossing angle up to 0.03 rad",
            why="`px0/c - h1 s`, `pz0 - px1 s` and `x0 + z0 tan + px1/ps1 ds` fuse on the device; since plan step 8 Hirata's `h0` is `(px^2 + py^2)/((1 + pz) + ps)` (`_boost_h`), so no O(1) difference feeds them: 1 ulp of scale over 3 turns on 10000 particles at 0.03 rad in either precision (5905.5 in Float64 until then, the cancellation of `1 + pz - ps` that `h1 s` carried onto px; Float32 dropped h0 altogether); y reads the fused `py1/ps1 ds`; py is one division by cos")
    abs(real(op.sin_ang)) <= sin(_ROUNDING_EDGE_BOOST_MAX) &&
        return _rounding_class(bitwise=(:py,), ulp=(:x, :px, :y, :z, :pz), ulp_bound=8, ulp_bound_float32=8,
            turns=3, regime="a Lorentz boost at a half crossing angle above 0.03 and up to 0.05 rad",
            why="the forward boost as up to 0.03 rad: since plan step 8 (`_boost_h`) at most 2 ulps of scale over 3 turns on 10000 particles at 41.5 mrad and 0.05 rad in either precision, times four to 8 (9863.25 at 0.05 rad in Float64 until then); py is one division by cos")
    return _rounding_class(bitwise=(:py,), ulp=(:x, :px, :y, :z, :pz), ulp_bound=65536,
        turns=3, regime="a Lorentz boost at a half crossing angle beyond 0.05 rad: outside every measured regime",
        measured=false,
        why="a boost beyond the largest measured half crossing angle (0.05 rad): not claimed (2 ulps of scale just beyond 0.05 rad on plan step 8's `_boost_h`; 11853.25 at 0.06 rad and 19926.5 at 0.1 before it); py is one division by cos")
end

@inline function track_particle(::NonSymplectic6DMap, boost::RevLorentzBoost, x0, px0, y0, py0, z0, pz0)
    ps0 = _ps_or_dead((one(pz0) + pz0)^2 - px0^2 - py0^2)
    h0 = _boost_h(px0, py0, pz0, ps0)

    x1 = x0 - z0 * boost.sin_ang
    x1 = x1 / (one(x1) + (px0 + h0 * boost.sin_ang) * boost.sin_ang / ps0)
    z1 = (z0 + h0 / ps0 * x1 * boost.sin_ang) * boost.cos_ang
    y1 = y0 - py0 / ps0 * x1 * boost.sin_ang

    pz1 = pz0 + px0 * boost.sin_ang
    px1 = (px0 + h0 * boost.sin_ang) * boost.cos_ang
    py1 = py0 * boost.cos_ang
    return x1, px1, y1, py1, z1, pz1
end

@inline (boost::RevLorentzBoost)(x0, px0, y0, py0, z0, pz0) =
    track_particle(boost.method, boost, x0, px0, y0, py0, z0, pz0)

# Cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl):
# the forward boost's edges (`_ROUNDING_EDGE_BOOST`, `_ROUNDING_EDGE_BOOST_MAX`).
function _cross_backend_rounding(op::RevLorentzBoost)
    abs(real(op.sin_ang)) <= sin(_ROUNDING_EDGE_BOOST) &&
        return _rounding_class(bitwise=(:py,), ulp=(:x, :px, :y, :z, :pz), ulp_bound=8, ulp_bound_float32=8,
            turns=3, regime="an inverse Lorentz boost at a half crossing angle up to 0.03 rad",
            why="the inverse boost's `x0 - z0 s`, `(px0 + h0 s) c` and `pz0 + px0 s` fuse on the device; since plan step 8 its `h0` is `_boost_h` as the forward boost's: at most 2 ulps of scale over 3 turns on 10000 particles at 0.03 rad in either precision (5892 in Float64 until then); y reads `py0/ps0 x1 s`; py is one multiply by cos")
    abs(real(op.sin_ang)) <= sin(_ROUNDING_EDGE_BOOST_MAX) &&
        return _rounding_class(bitwise=(:py,), ulp=(:x, :px, :y, :z, :pz), ulp_bound=8, ulp_bound_float32=8,
            turns=3, regime="an inverse Lorentz boost at a half crossing angle above 0.03 and up to 0.05 rad",
            why="the inverse boost as up to 0.03 rad: since plan step 8 (`_boost_h`) at most 2 ulps of scale over 3 turns on 10000 particles above 0.03 and up to 0.05 rad in either precision, times four to 8 (9802 at 0.05 rad in Float64 until then); py is one multiply by cos")
    return _rounding_class(bitwise=(:py,), ulp=(:x, :px, :y, :z, :pz), ulp_bound=65536,
        turns=3, regime="an inverse Lorentz boost at a half crossing angle beyond 0.05 rad: outside every measured regime",
        measured=false,
        why="an inverse boost beyond the largest measured half crossing angle (0.05 rad): not claimed (1 ulp of scale just beyond 0.05 rad on plan step 8's `_boost_h`; 11747.5 at 0.06 rad and 19435 at 0.1 before it); py is one multiply by cos")
end

# `Number`, not `Real`: a crossing angle is a legitimate thing to differentiate
# with respect to, and a dual number or a complex step is not a `Real`. `T` is
# the caller's: `numeric_type(spec)` from a spec, the floor promotion from the
# direct form (until 2026-10-16 it was `typeof(float(angle))` here, so a
# Float32 angle narrowed the boost to Float32 silently).
function _lorentz_boost(::Type{B}, ::Type{T}, angle::Number, method::AbstractTrackingMethod) where {B,T}
    θ = T(angle)
    c = cos(θ)
    s = sin(θ)
    return B{typeof(method),T}(method, θ, c, s, s / c)
end
