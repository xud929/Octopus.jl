export CrabDispersionSpec, MomentumDispersionSpec, XYCouplingSpec,
       CrabDispersion, MomentumDispersion, XYCouplingMode, XY_MODEA, XY_MODEB, XYCoupling

abstract type CrabDispersionSpec{T} end
abstract type MomentumDispersionSpec{T} end
abstract type XYCouplingSpec{T} end

function _spec_params(; kwargs...)
    return Dict{Symbol,Any}(Symbol(k) => v for (k, v) in pairs(kwargs))
end

"""
    _CANONICAL_DISPERSION_NOTE

The ONE statement of the dispersion convention, spliced into the `meaning` of
every `zeta`/`eta` parameter of every kind (the crab and momentum dispersion
maps, the chromaticity kick, the radiation element, the linear 6D map); the
suite derives that set from the registry by name and requires the statement on
each. A dispersion parameter means the CANONICAL pair of
`docs/theory/twiss_dispersion.md` (D6)-(D8), as `TwissDispersionAnalysis`
reports it (owner decision 2026-10-18): composing the maps as the elements do
(coupling, then eta, then zeta) on the dispersive subspace gives
`r = zeta z + eta pz` and `pz_out = h pz` with `h = 1 - zeta' S4 eta`, i.e.
(D6) exactly. Stated where the parameter is declared rather than once on the
strong-beam builder, because a convention stated once is not stated at every
consumer (2026-10-18 audit, F-99; the lesson of the same day).
"""
const _CANONICAL_DISPERSION_NOTE = "Convention: the CANONICAL dispersion of docs/theory/twiss_dispersion.md (D6)-(D8), as TwissDispersionAnalysis reports it; the map realises (D6) exactly, r = zeta z + eta pz with pz scaled by h = 1 - zeta' S4 eta. Xsuite's dx, dpx, dy, dpy are the slope eta/h: equal to the canonical eta when no crab dispersion acts beside it (h = 1), otherwise to be converted by (D8), eta = h slope, before being passed here. MAD-X's deltap dispersion equals that slope on the coasting cells where it was compared (h = 1) and is a forced-4D response, not eta/h, on a bunched or crab-coupled lattice (unverified against MAD-X as of 2026-10-22; the theory note's section 8.2 carries the same qualification). zeta is the same in both conventions"

# The named parameters in `numeric_type(spec)`, the one rule of every kind: the
# stored type of a `Spec{T}` form, else the Float64-floor promotion of the
# stored parameters (until 2026-10-16 the stored values' own float types).
# Each key is read through `_declared_param` (src/knowledge/Knowledge.jl): an
# absent key takes the default its schema declares -- every coefficient of the
# three linear maps declares 0 -- and a key with no declared default is refused
# by name. The flexible form `ElementSpec{:crab_dispersion}(; zeta1=...)` died
# here with a raw `KeyError: key :zeta2 not found` (2026-10-18 audit, F-55),
# then was refused by name for the three defaulted coefficients it had every
# right to omit (F-93); the knob contract's unset-knob probe relies on the knob
# guard firing before this lookup either way.
function _float_params(spec::ElementSpec, keys::Symbol...)
    T = numeric_type(spec)
    return map(k -> T(_declared_param(spec, k)), keys)
end

# Element type for a friendly linear-map constructor called WITHOUT its `{T}`.
#
# These four constructors used to hard-code `{Float64}` and then convert with
# `T(value)`, so a `Dual` or `Complex` parameter died with `Float64(::Dual)`
# unless the caller spelled `Spec{T}` -- while every lattice magnet promotes
# automatically through `numeric_type(spec)`. That inconsistency is what made
# the `T<:Number` widening only half delivered (2026-08-05_b audit, U9-6).
#
# `Float64` is a FLOOR, not just a fallback: integers, rationals and Float32
# still land on Float64 exactly as before, so this only ever widens. Narrowing
# (a genuinely Float32 spec) stays behind the explicit `Spec{Float32}` form,
# because the symplecticity tolerances downstream are calibrated per precision
# and silently narrowing on an argument's type would be a surprise.
#
# Only values of the named parameters are considered. Extra kwargs are stored
# as descriptive metadata and may be numbers with no bearing on the arithmetic
# -- promoting over `some_count=2` would be a real bug.
function _linear_map_eltype(values...)
    T = Float64
    for v in values
        if v isa Number
            T = promote_type(T, typeof(v))
        elseif v isa Union{Tuple,AbstractArray}
            for u in v
                u isa Number && (T = promote_type(T, typeof(u)))
            end
        end
    end
    return T
end

"""
    CrabDispersionSpec{T=Float64}(; zeta1=0, zeta2=0, zeta3=0, zeta4=0,
                                  tracking_method=Symplectic6DMap(), kwargs...)

Create an `ElementSpec{:crab_dispersion}`. The `zeta` fields define a
six-dimensional symplectic crab-dispersion coordinate transform. Extra keyword
arguments are stored as descriptive spec metadata.

Without the explicit `{T}`, the element type is inferred by promoting the
named parameters over a `Float64` floor, so a `Dual` or `Complex` parameter
differentiates without the caller having to spell the type — matching how
every lattice magnet promotes through `numeric_type(spec)` (2026-08-05_b
audit, U9-6). Integers, rationals and `Float32` still land on `Float64`;
narrowing stays behind the explicit `{T}` form. Extra keyword arguments are
descriptive metadata and take no part in the promotion.
"""
CrabDispersionSpec(; zeta1=0, zeta2=0, zeta3=0, zeta4=0, numeric_type=nothing, kwargs...) =
    _floor_form(CrabDispersionSpec{something(numeric_type, _linear_map_eltype(zeta1, zeta2, zeta3, zeta4))}(;
        zeta1=zeta1, zeta2=zeta2, zeta3=zeta3, zeta4=zeta4, kwargs...), numeric_type)
# The typed forms of the three linear maps convert a number to `T` and keep a
# knob expression as given (`_as_number_or_expression`, design D10): the
# expression resolves at compile, where `_float_params` converts the value.
function (::Type{CrabDispersionSpec{T}})(; zeta1=zero(T), zeta2=zero(T),
                                        zeta3=zero(T), zeta4=zero(T),
                                        tracking_method=Symplectic6DMap(),
                                        kwargs...) where {T}
    return ElementSpec{:crab_dispersion}(_stamp_numeric_type!(
        _spec_params(; zeta1=_as_number_or_expression(T, zeta1), zeta2=_as_number_or_expression(T, zeta2),
                     zeta3=_as_number_or_expression(T, zeta3), zeta4=_as_number_or_expression(T, zeta4),
                     tracking_method=tracking_method, kwargs...), T),
    )
end

# The object conveniences of the three linear maps take some parameters from
# their object; a flat keyword for one of them beside the object is a second
# spelling of one value, refused by name as `Linear6DSpec(o1, o2)` refuses its
# optics keywords and the keyword-optics consumers refuse flat keywords beside
# `optics` (stage-1 review lead S1-1: the caller's keyword was spliced after the
# object's and silently replaced it).
function _refuse_object_keywords(who::AbstractString, object::AbstractString, determined::Tuple, kwargs)
    clash = [k for k in keys(kwargs) if k in determined]
    isempty(clash) || throw(ArgumentError(
        "$(who) takes $(join(string.(determined), ", ")) from the $(object); $(join(string.(clash), ", ")) " *
        "cannot be given beside it (give one form)"))
    return nothing
end
const _CRAB_DISPERSION_OBJECT_KEYS = (:zeta1, :zeta2, :zeta3, :zeta4)

"""
    CrabDispersionSpec(d::CanonicalDispersion; kwargs...)
    CrabDispersionSpec{T}(d::CanonicalDispersion; kwargs...)

The crab-dispersion factor `M_zeta` of a [`CanonicalDispersion`](@ref): the
spec with `zeta1..zeta4 = d.zeta` (design docs/design/linear_optics.md D9).
A `zeta1..zeta4` keyword beside `d` is refused by name (give one form); every
other keyword passes to the keyword form.
"""
function CrabDispersionSpec(d::CanonicalDispersion{T}; kwargs...) where {T}
    _refuse_object_keywords("CrabDispersionSpec(d)", "CanonicalDispersion", _CRAB_DISPERSION_OBJECT_KEYS, kwargs)
    return CrabDispersionSpec(; zeta1=d.zeta[1], zeta2=d.zeta[2], zeta3=d.zeta[3], zeta4=d.zeta[4], kwargs...)
end
function (::Type{CrabDispersionSpec{T}})(d::CanonicalDispersion; kwargs...) where {T}
    _refuse_object_keywords("CrabDispersionSpec{$(T)}(d)", "CanonicalDispersion", _CRAB_DISPERSION_OBJECT_KEYS, kwargs)
    return CrabDispersionSpec{T}(; zeta1=d.zeta[1], zeta2=d.zeta[2], zeta3=d.zeta[3], zeta4=d.zeta[4], kwargs...)
end

# `T<:Number` rather than `T<:AbstractFloat`: a dual number is `<:Real` and a
# truncated power series is `<:Number`, so the tighter bound refuses a parameter
# derivative outright. Float64 still satisfies it, so nothing else changes.
"""
    CrabDispersion{M,FloatT}

Compiled runtime (`compile_runtime`) for `ElementSpec{:crab_dispersion}`, built
by `CrabDispersionSpec`. Zero-length symplectic map coupling the transverse
plane to `z`: each transverse coordinate gains its `zeta` coefficient times
`z`, and `pz` absorbs the conjugate combination. The runtime layer is an
implementation detail (AGENTS.md) and may change.
"""
struct CrabDispersion{M<:AbstractTrackingMethod,FloatT <: Number} <: AbstractTrackOp
    method::M
    zeta1::FloatT
    zeta2::FloatT
    zeta3::FloatT
    zeta4::FloatT
end

CrabDispersion{T}(zeta1, zeta2, zeta3, zeta4) where {T<:Number} =
    CrabDispersion(Symplectic6DMap(), T(zeta1), T(zeta2), T(zeta3), T(zeta4))

@element_spec begin
    kind = :crab_dispersion
    spec_type = ElementSpec{:crab_dispersion}
    friendly_constructor = CrabDispersionSpec
    runtime_type = CrabDispersion
    description = "Flexible crab-dispersion element specification."
    keywords = [:crab_dispersion]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        zeta1=ParamMeta(type=Real, default=0, meaning="x-z crab dispersion coefficient. " * _CANONICAL_DISPERSION_NOTE),
        zeta2=ParamMeta(type=Real, default=0, meaning="px-z crab dispersion coefficient. " * _CANONICAL_DISPERSION_NOTE),
        zeta3=ParamMeta(type=Real, default=0, meaning="y-z crab dispersion coefficient. " * _CANONICAL_DISPERSION_NOTE),
        zeta4=ParamMeta(type=Real, default=0, meaning="py-z crab dispersion coefficient. " * _CANONICAL_DISPERSION_NOTE),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,
    )
    # Registry example at a typical beam (plan step 8, the owner's answer 14 of 2026-12-08; 275 GeV protons, the GPU
    # survey's fixed point; values and sources in that batch's record): the crab dispersion of a
    # 12.5 mrad half crossing angle (the patch example's), 0.75 mm over sigma_z 6 cm; 0.1 (6 mm) until then.
    example = CrabDispersionSpec(zeta1=0.0125)
    construction_help = "Friendly constructor: CrabDispersionSpec{T}(; zeta1, zeta2, zeta3, zeta4, tracking_method=Symplectic6DMap(), kwargs...). Equivalent flexible form: ElementSpec{:crab_dispersion}(; zeta1=zeta1, zeta2=zeta2, zeta3=zeta3, zeta4=zeta4, tracking_method=tracking_method, kwargs...). Extra keyword arguments are stored as metadata. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form CrabDispersionSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

CrabDispersion(spec::ElementSpec{:crab_dispersion}, method::AbstractTrackingMethod=tracking_method(spec)) =
    CrabDispersion(method, _float_params(spec, :zeta1, :zeta2, :zeta3, :zeta4)...)

@inline function track_particle(::Symplectic6DMap, elem::CrabDispersion, x0, px0, y0, py0, z0, pz0)
    pz1 = pz0 + elem.zeta2*x0 - elem.zeta1*px0 + elem.zeta4*y0 - elem.zeta3*py0
    x1 = x0 + elem.zeta1*z0
    px1 = px0 + elem.zeta2*z0
    y1 = y0 + elem.zeta3*z0
    py1 = py0 + elem.zeta4*z0
    return x1, px1, y1, py1, z0, pz1
end

@inline (elem::CrabDispersion)(x0, px0, y0, py0, z0, pz0) =
    track_particle(elem.method, elem, x0, px0, y0, py0, z0, pz0)

# Cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl): a
# coordinate written with a zero coefficient, `x0 + 0 z0`, comes back as it was
# under any fusion (untouched); one written with a nonzero coefficient is fused
# on the device and rounded twice on the host.
function _cross_backend_rounding(op::CrabDispersion)
    zetas = (op.zeta1, op.zeta2, op.zeta3, op.zeta4)
    all(iszero, zetas) && return _rounding_class(untouched=_COORDINATE_NAMES, ulp_bound_float32=0,
        turns=3, regime="crab dispersion with every zeta zero: the identity",
        why="every crab-dispersion coefficient is zero: each coordinate gains an exact zero and comes back as it was")
    moved = Tuple(c for (c, v) in zip((:x, :px, :y, :py), zetas) if !iszero(v))
    return _rounding_class(untouched=(Tuple(c for c in (:x, :px, :y, :py) if !(c in moved))..., :z),
                           ulp=(moved..., :pz), ulp_bound=8, ulp_bound_float32=16,
        turns=3, regime="crab dispersion with a zeta set",
        why="`x += zeta1 z`, `pz += zeta2 x - zeta1 px + ...`: the device fuses the products with the sums, the host rounds twice (23% of 1e5 particles part in x at zeta1 = 0.1; 2 ulps of scale over 3 turns); a coordinate with a zero coefficient comes back as it was; z is never written")
end

"""
    MomentumDispersionSpec{T=Float64}(; eta1=0, eta2=0, eta3=0, eta4=0,
                                      tracking_method=Symplectic6DMap(), kwargs...)

Create an `ElementSpec{:momentum_dispersion}`. Extra keyword arguments are
stored as descriptive spec metadata.

Without the explicit `{T}`, the element type is inferred by promoting the
named parameters over a `Float64` floor, so a `Dual` or `Complex` parameter
differentiates without the caller having to spell the type — matching how
every lattice magnet promotes through `numeric_type(spec)` (2026-08-05_b
audit, U9-6). Integers, rationals and `Float32` still land on `Float64`;
narrowing stays behind the explicit `{T}` form. Extra keyword arguments are
descriptive metadata and take no part in the promotion.
"""
MomentumDispersionSpec(; eta1=0, eta2=0, eta3=0, eta4=0, numeric_type=nothing, kwargs...) =
    _floor_form(MomentumDispersionSpec{something(numeric_type, _linear_map_eltype(eta1, eta2, eta3, eta4))}(;
        eta1=eta1, eta2=eta2, eta3=eta3, eta4=eta4, kwargs...), numeric_type)
function (::Type{MomentumDispersionSpec{T}})(; eta1=zero(T), eta2=zero(T),
                                            eta3=zero(T), eta4=zero(T),
                                            tracking_method=Symplectic6DMap(),
                                            kwargs...) where {T}
    return ElementSpec{:momentum_dispersion}(_stamp_numeric_type!(
        _spec_params(; eta1=_as_number_or_expression(T, eta1), eta2=_as_number_or_expression(T, eta2),
                     eta3=_as_number_or_expression(T, eta3), eta4=_as_number_or_expression(T, eta4),
                     tracking_method=tracking_method, kwargs...), T),
    )
end

const _MOMENTUM_DISPERSION_OBJECT_KEYS = (:eta1, :eta2, :eta3, :eta4)

"""
    MomentumDispersionSpec(d::CanonicalDispersion; kwargs...)
    MomentumDispersionSpec{T}(d::CanonicalDispersion; kwargs...)

The momentum-dispersion factor `M_eta` of a [`CanonicalDispersion`](@ref):
the spec with `eta1..eta4 = d.eta`, the canonical eta (design
docs/design/linear_optics.md D9). An `eta1..eta4` keyword beside `d` is
refused by name (give one form); every other keyword passes to the keyword
form.
"""
function MomentumDispersionSpec(d::CanonicalDispersion{T}; kwargs...) where {T}
    _refuse_object_keywords("MomentumDispersionSpec(d)", "CanonicalDispersion", _MOMENTUM_DISPERSION_OBJECT_KEYS, kwargs)
    return MomentumDispersionSpec(; eta1=d.eta[1], eta2=d.eta[2], eta3=d.eta[3], eta4=d.eta[4], kwargs...)
end
function (::Type{MomentumDispersionSpec{T}})(d::CanonicalDispersion; kwargs...) where {T}
    _refuse_object_keywords("MomentumDispersionSpec{$(T)}(d)", "CanonicalDispersion", _MOMENTUM_DISPERSION_OBJECT_KEYS, kwargs)
    return MomentumDispersionSpec{T}(; eta1=d.eta[1], eta2=d.eta[2], eta3=d.eta[3], eta4=d.eta[4], kwargs...)
end

# `T<:Number` rather than `T<:AbstractFloat`: a dual number is `<:Real` and a
# truncated power series is `<:Number`, so the tighter bound refuses a parameter
# derivative outright. Float64 still satisfies it, so nothing else changes.
"""
    MomentumDispersion{M,FloatT}

Compiled runtime (`compile_runtime`) for `ElementSpec{:momentum_dispersion}`,
built by `MomentumDispersionSpec`. Zero-length symplectic map coupling the
transverse plane to `pz`: each transverse coordinate gains its `eta`
coefficient times `pz`, and `z` absorbs the conjugate combination. The runtime
layer is an implementation detail (AGENTS.md) and may change.
"""
struct MomentumDispersion{M<:AbstractTrackingMethod,FloatT <: Number} <: AbstractTrackOp
    method::M
    eta1::FloatT
    eta2::FloatT
    eta3::FloatT
    eta4::FloatT
end

MomentumDispersion{T}(eta1, eta2, eta3, eta4) where {T<:Number} =
    MomentumDispersion(Symplectic6DMap(), T(eta1), T(eta2), T(eta3), T(eta4))

@element_spec begin
    kind = :momentum_dispersion
    spec_type = ElementSpec{:momentum_dispersion}
    friendly_constructor = MomentumDispersionSpec
    runtime_type = MomentumDispersion
    description = "Flexible momentum-dispersion element specification."
    keywords = [:momentum_dispersion]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        eta1=ParamMeta(type=Real, default=0, meaning="x-pz momentum dispersion coefficient. " * _CANONICAL_DISPERSION_NOTE),
        eta2=ParamMeta(type=Real, default=0, meaning="px-pz momentum dispersion coefficient. " * _CANONICAL_DISPERSION_NOTE),
        eta3=ParamMeta(type=Real, default=0, meaning="y-pz momentum dispersion coefficient. " * _CANONICAL_DISPERSION_NOTE),
        eta4=ParamMeta(type=Real, default=0, meaning="py-pz momentum dispersion coefficient. " * _CANONICAL_DISPERSION_NOTE),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,
    )
    example = MomentumDispersionSpec(eta1=0.2)
    construction_help = "Friendly constructor: MomentumDispersionSpec{T}(; eta1, eta2, eta3, eta4, tracking_method=Symplectic6DMap(), kwargs...). Equivalent flexible form: ElementSpec{:momentum_dispersion}(; eta1=eta1, eta2=eta2, eta3=eta3, eta4=eta4, tracking_method=tracking_method, kwargs...). Extra keyword arguments are stored as metadata. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form MomentumDispersionSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

MomentumDispersion(spec::ElementSpec{:momentum_dispersion}, method::AbstractTrackingMethod=tracking_method(spec)) =
    MomentumDispersion(method, _float_params(spec, :eta1, :eta2, :eta3, :eta4)...)

@inline function track_particle(::Symplectic6DMap, elem::MomentumDispersion, x0, px0, y0, py0, z0, pz0)
    z1 = z0 - elem.eta2*x0 + elem.eta1*px0 - elem.eta4*y0 + elem.eta3*py0
    x1 = x0 + elem.eta1*pz0
    px1 = px0 + elem.eta2*pz0
    y1 = y0 + elem.eta3*pz0
    py1 = py0 + elem.eta4*pz0
    return x1, px1, y1, py1, z1, pz0
end

@inline (elem::MomentumDispersion)(x0, px0, y0, py0, z0, pz0) =
    track_particle(elem.method, elem, x0, px0, y0, py0, z0, pz0)

# Cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl), as
# for `CrabDispersion` with the roles of z and pz exchanged.
function _cross_backend_rounding(op::MomentumDispersion)
    etas = (op.eta1, op.eta2, op.eta3, op.eta4)
    all(iszero, etas) && return _rounding_class(untouched=_COORDINATE_NAMES, ulp_bound_float32=0,
        turns=3, regime="momentum dispersion with every eta zero: the identity",
        why="every dispersion coefficient is zero: each coordinate gains an exact zero and comes back as it was")
    moved = Tuple(c for (c, v) in zip((:x, :px, :y, :py), etas) if !iszero(v))
    return _rounding_class(untouched=(Tuple(c for c in (:x, :px, :y, :py) if !(c in moved))..., :pz),
                           ulp=(moved..., :z), ulp_bound=8, ulp_bound_float32=16,
        turns=3, regime="momentum dispersion with an eta set",
        why="`x += eta1 pz`, `z -= eta2 x - eta1 px + ...`: fused on the device, rounded twice on the host (34% of 1e5 particles part in x at eta1 = 0.2; 2 ulps of scale over 3 turns); a coordinate with a zero coefficient comes back as it was; pz is never written")
end

@enum XYCouplingMode::UInt8 XY_MODEA=1 XY_MODEB=2

"""Convention selector for the `XYCoupling` map: which of its two coupling branches `track_particle` applies (Edwards-Teng form 1 or 2; zero coefficients in form 1, the default, give the identity, in form 2 the exchange of the transverse planes). The former zero member `XY_UNDEF` was retired on 2026-11-21 (design D14)."""
XYCouplingMode

"""`XYCoupling` mode selecting the first coupling branch of the map (the default)."""
XY_MODEA

"""`XYCoupling` mode selecting the second coupling branch, with the roles of the `(x, px)` and `(y, py)` blocks swapped relative to `XY_MODEA`."""
XY_MODEB

# The mode of an Edwards-Teng form (docs/design/linear_optics.md D2): form 1 is
# V1 = XY_MODEA, form 2 is V2 = XY_MODEB, entry for entry (pinned by the suite's
# "Edwards-Teng: the coupled construction" testset against `_edwards_teng_V`).
_coupling_mode(form::Integer) = form == 1 ? XY_MODEA : form == 2 ? XY_MODEB :
    throw(ArgumentError("an Edwards-Teng form is 1 or 2; got $(form)"))
_coupling_mode(t::EdwardsTengTwiss) = _coupling_mode(t.form)

"""
    XYCouplingSpec{T=Float64}(; r1=0, r2=0, r3=0, r4=0, mode=XY_MODEA,
                              tracking_method=Symplectic6DMap(), kwargs...)

Create an `ElementSpec{:xy_coupling}` for a transverse x-y coupling coordinate
transform. Extra keyword arguments are stored as descriptive spec metadata.

Without the explicit `{T}`, the element type is inferred by promoting the
named parameters over a `Float64` floor, so a `Dual` or `Complex` parameter
differentiates without the caller having to spell the type — matching how
every lattice magnet promotes through `numeric_type(spec)` (2026-08-05_b
audit, U9-6). Integers, rationals and `Float32` still land on `Float64`;
narrowing stays behind the explicit `{T}` form. Extra keyword arguments are
descriptive metadata and take no part in the promotion.
"""
XYCouplingSpec(; r1=0, r2=0, r3=0, r4=0, numeric_type=nothing, kwargs...) =
    _floor_form(XYCouplingSpec{something(numeric_type, _linear_map_eltype(r1, r2, r3, r4))}(;
        r1=r1, r2=r2, r3=r3, r4=r4, kwargs...), numeric_type)
function (::Type{XYCouplingSpec{T}})(; r1=zero(T), r2=zero(T), r3=zero(T),
                                    r4=zero(T), mode::XYCouplingMode=XY_MODEA,
                                    tracking_method=Symplectic6DMap(),
                                    kwargs...) where {T}
    return ElementSpec{:xy_coupling}(_stamp_numeric_type!(
        _spec_params(; r1=_as_number_or_expression(T, r1), r2=_as_number_or_expression(T, r2),
                     r3=_as_number_or_expression(T, r3), r4=_as_number_or_expression(T, r4), mode=mode,
                     tracking_method=tracking_method, kwargs...), T),
    )
end

const _XY_COUPLING_OBJECT_KEYS = (:r1, :r2, :r3, :r4, :mode)

"""
    XYCouplingSpec(t::EdwardsTengTwiss; kwargs...)
    XYCouplingSpec{T}(t::EdwardsTengTwiss; kwargs...)

The transverse coupling factor `V_form(R)` of an [`EdwardsTengTwiss`](@ref):
the spec with `r1..r4 = t.R` and `mode = XY_MODEA` for form 1, `XY_MODEB` for
form 2 (design docs/design/linear_optics.md D2, D9). An `r1..r4` or `mode`
keyword beside `t` is refused by name (give one form; the form chooses the
mode); every other keyword passes to the keyword form.
"""
function XYCouplingSpec(t::EdwardsTengTwiss{T}; kwargs...) where {T}
    _refuse_object_keywords("XYCouplingSpec(t)", "EdwardsTengTwiss", _XY_COUPLING_OBJECT_KEYS, kwargs)
    return XYCouplingSpec(; r1=t.R[1], r2=t.R[2], r3=t.R[3], r4=t.R[4], mode=_coupling_mode(t), kwargs...)
end
function (::Type{XYCouplingSpec{T}})(t::EdwardsTengTwiss; kwargs...) where {T}
    _refuse_object_keywords("XYCouplingSpec{$(T)}(t)", "EdwardsTengTwiss", _XY_COUPLING_OBJECT_KEYS, kwargs)
    return XYCouplingSpec{T}(; r1=t.R[1], r2=t.R[2], r3=t.R[3], r4=t.R[4], mode=_coupling_mode(t), kwargs...)
end

# `T<:Number` rather than `T<:AbstractFloat`: a dual number is `<:Real` and a
# truncated power series is `<:Number`, so the tighter bound refuses a parameter
# derivative outright. Float64 still satisfies it, so nothing else changes.
"""
    XYCoupling{M,FloatT}

Compiled runtime (`compile_runtime`) for `ElementSpec{:xy_coupling}`, built by
`XYCouplingSpec`. Zero-length linear map mixing `(x, px)` with `(y, py)`
through the coefficients `r1..r4`, normalized by
`1/sqrt(1 + r1*r4 - r2*r3)`; `mode` selects which of the two coupling branches
applies (zero coefficients in `XY_MODEA` give the identity), and `z`, `pz` are untouched. The
runtime layer is an implementation detail (AGENTS.md) and may change.
"""
struct XYCoupling{M<:AbstractTrackingMethod,FloatT <: Number} <: AbstractTrackOp
    method::M
    r1::FloatT
    r2::FloatT
    r3::FloatT
    r4::FloatT
    mode::XYCouplingMode

    function XYCoupling{M,FloatT}(method::M, r1::FloatT, r2::FloatT, r3::FloatT,
                                  r4::FloatT, mode::XYCouplingMode) where {M,FloatT}
        # Checked HERE, not in the kernel (2026-08-05_b audit, U9-8). The map
        # scales by `g = 1/sqrt(1 + r1*r4 - r2*r3)`, and a determinant at or
        # below zero made `sqrt` throw a bare DomainError from inside
        # `track_particle` -- naming neither the element nor which of the four
        # parameters was wrong, and from a kernel, where a throw is also a
        # device-IR problem. Construction is the only place that can say what
        # went wrong.
        #
        # `real` so the check works on the complex-step and Dual axes this type
        # is generic over; the determinant of a physical coupling block is real.
        det = 1 + r1 * r4 - r2 * r3
        if isfinite(real(det)) && real(det) <= 0
            throw(ArgumentError(
                "XYCoupling is not invertible: 1 + r1*r4 - r2*r3 = $(real(det)) " *
                "must be positive, because the map scales by 1/sqrt of it. " *
                "Got r1=$(r1), r2=$(r2), r3=$(r3), r4=$(r4)."))
        end
        return new{M,FloatT}(method, r1, r2, r3, r4, mode)
    end
end

@element_spec begin
    kind = :xy_coupling
    spec_type = ElementSpec{:xy_coupling}
    friendly_constructor = XYCouplingSpec
    runtime_type = XYCoupling
    description = "Flexible transverse x-y coupling element specification."
    keywords = [:xy_coupling]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        r1=ParamMeta(type=Real, default=0, meaning="coupling coefficient r1: entry (1,1) of the Edwards-Teng matrix R = [r1 r2; r3 r4] of docs/theory/twiss_dispersion.md (T2), the map being V1(R) = lambda [I adj(R); -R I] (XY_MODEA) or V2(R) = lambda [adj(R) I; I -R] (XY_MODEB) with lambda = 1/sqrt(1 + det R); the same R as Beam's coupling and as ChromaticityKickSpec's and LumpedRadSpec's R, NOT Linear6DSpec's block R1/R2"),
        r2=ParamMeta(type=Real, default=0, meaning="coupling coefficient r2, entry (1,2) of the Edwards-Teng matrix R (see r1)"),
        r3=ParamMeta(type=Real, default=0, meaning="coupling coefficient r3, entry (2,1) of the Edwards-Teng matrix R (see r1)"),
        r4=ParamMeta(type=Real, default=0, meaning="coupling coefficient r4, entry (2,2) of the Edwards-Teng matrix R (see r1)"),
        # Every value of the enum, derived from it (2026-10-18 audit, F-97: the
        # schema once declared two values while the runtime accepted a third,
        # XY_UNDEF; that member was retired on 2026-11-21, design D14, so the
        # enum is the two Edwards-Teng forms and nothing else).
        mode=ParamMeta(type=XYCouplingMode, default=XY_MODEA, alternatives=Tuple(instances(XYCouplingMode)),
                       meaning="coupling convention: XY_MODEA (the default, Edwards-Teng form 1) and XY_MODEB (form 2) select which coupling branch the map applies, with the roles of the (x, px) and (y, py) blocks exchanged between them; zero coefficients in XY_MODEA give the identity, in XY_MODEB the exchange of the transverse planes (the former zero member XY_UNDEF, the identity, was retired 2026-11-21, design D14)"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,
    )
    example = XYCouplingSpec(r1=0.01)
    construction_help = "Friendly constructor: XYCouplingSpec{T}(; r1, r2, r3, r4, mode=XY_MODEA, tracking_method=Symplectic6DMap(), kwargs...), or XYCouplingSpec{T}(t::EdwardsTengTwiss; kwargs...) taking r1..r4 = t.R and mode from t.form (1 = XY_MODEA, 2 = XY_MODEB) and refusing an r1..r4 or mode keyword beside t by name, the recommended form when the coupling comes from a LinearOptics point (XYCouplingSpec(o.twiss), design D15). Equivalent flexible form: ElementSpec{:xy_coupling}(; r1=r1, r2=r2, r3=r3, r4=r4, mode=mode, tracking_method=tracking_method, kwargs...). Extra keyword arguments are stored as metadata. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form XYCouplingSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

# Restored explicitly: defining an inner constructor above removes Julia's
# automatic outer one, and the spec path calls this six-argument form.
XYCoupling(method::M, r1::Number, r2::Number, r3::Number, r4::Number,
           mode::XYCouplingMode) where {M<:AbstractTrackingMethod} =
    XYCoupling{M,promote_type(typeof(r1), typeof(r2), typeof(r3), typeof(r4))}(
        method, promote(r1, r2, r3, r4)..., mode)

# `::Number`, not a strict same-type `::T`: the natural `XYCoupling(0.01, 0, 0, 0)`
# was a MethodError, because writing an exact zero as `0` rather than `0.0` is
# what anyone does. Same strict-signature class as the `_curv_sin` /
# `_sol_log_over_h` fixes, one layer up; the spec path already promoted
# correctly, so only these two convenience forms were affected (2026-08-05_b
# audit, U9-7). Promotion is delegated to the six-argument method above so
# there is one promotion rule, not three.
XYCoupling(r1::Number, r2::Number, r3::Number, r4::Number) =
    XYCoupling(Symplectic6DMap(), r1, r2, r3, r4, XY_MODEA)
XYCoupling(r1::Number, r2::Number, r3::Number, r4::Number, mode::XYCouplingMode) =
    XYCoupling(Symplectic6DMap(), r1, r2, r3, r4, mode)
XYCoupling(spec::ElementSpec{:xy_coupling}, method::AbstractTrackingMethod=tracking_method(spec)) =
    XYCoupling(method, _float_params(spec, :r1, :r2, :r3, :r4)..., _declared_param(spec, :mode))

@inline function track_particle(::Symplectic6DMap, elem::XYCoupling, x0, px0, y0, py0, z0, pz0)
    g = inv(sqrt(1 + elem.r1*elem.r4 - elem.r2*elem.r3))
    if elem.mode == XY_MODEA
        x1 = g*(x0 + elem.r4*y0 - elem.r2*py0)
        px1 = g*(px0 - elem.r3*y0 + elem.r1*py0)
        y1 = g*(-elem.r1*x0 - elem.r2*px0 + y0)
        py1 = g*(-elem.r3*x0 - elem.r4*px0 + py0)
    else
        x1 = g*(elem.r4*x0 - elem.r2*px0 + y0)
        px1 = g*(-elem.r3*x0 + elem.r1*px0 + py0)
        y1 = g*(x0 - elem.r1*y0 - elem.r2*py0)
        py1 = g*(px0 - elem.r3*y0 - elem.r4*py0)
    end
    return x1, px1, y1, py1, z0, pz0
end

@inline (elem::XYCoupling)(x0, px0, y0, py0, z0, pz0) =
    track_particle(elem.method, elem, x0, px0, y0, py0, z0, pz0)

# The regime edge of the coupling map's cross-backend rounding class (plan
# step 6, unit FX1; the review's lead R1-5): the largest coefficient
# `max |r_i|`. Measured on 10000 particles over 3 turns: at most 3.25 ulps of
# scale with coefficients up to 0.5.
const _ROUNDING_EDGE_XY_COUPLING = 0.5

# Cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl).
function _cross_backend_rounding(op::XYCoupling)
    coefficient = max(abs(real(op.r1)), abs(real(op.r2)), abs(real(op.r3)), abs(real(op.r4)))
    coefficient <= _ROUNDING_EDGE_XY_COUPLING &&
        return _rounding_class(untouched=(:z, :pz), ulp=(:x, :px, :y, :py), ulp_bound=16, ulp_bound_float32=16,
            turns=3, regime="an x-y coupling map with coefficients up to 0.5",
            why="the fused sums `g (x0 + r4 y0 - r2 py0)` the device rounds once and the host twice (0.6% of 1e5 particles part in px at r1 = 0.01; at most 3.25 ulps of scale over 3 turns on 10000 particles up to 0.5); z, pz are never written")
    return _rounding_class(untouched=(:z, :pz), ulp=(:x, :px, :y, :py), ulp_bound=16,
        turns=3, regime="an x-y coupling map with a coefficient beyond 0.5: outside every measured regime",
        measured=false,
        why="an x-y coupling map beyond the largest measured coefficient (0.5): not claimed; z, pz are never written")
end
