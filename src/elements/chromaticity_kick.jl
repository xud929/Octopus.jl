export ChromaticityKickSpec, ChromaticityKick

abstract type ChromaticityKickSpec{T} end

"""
    ChromaticityKickSpec{T=Float64}(; xi, beta, alpha=(0,0,0), zeta=(0,0,0,0), eta=(0,0,0,0), R=(0,0,0,0), ...)
    ChromaticityKickSpec{T=Float64}(; xi, optics::LinearOptics, ...)

Create a symplectic chromaticity kick. The horizontal and vertical phase
advances depend on the longitudinal momentum offset `pz`. To complete the
six-dimensional symplectic map, the kick also changes the conjugate
longitudinal coordinate `z` by the chromatic transverse actions.

`beta` and `alpha` may use the shared three-plane optics interface; this
element uses only their horizontal and vertical components. Legacy
two-component tuples remain accepted. `R = (r1, r2, r3, r4)` is the Edwards-Teng
coupling matrix of [`XYCouplingSpec`](@ref), applied in the form stored as
`form` (1, `XY_MODEA`, from the flat keywords), the same `R` as `Beam`'s
coupling and NOT the block `R1`/`R2` of `Linear6DSpec`. The recommended
spelling, `optics = o`, takes `beta`, `alpha`, `zeta`, `eta`, `R` and the form
from a [`LinearOptics`](@ref) point (design `docs/design/linear_optics.md`, D11,
D15); the flat keywords are then refused beside it, and a form-2 point stores `form = 2`
and couples in `XY_MODEB`. `form = 2` beside the flat keywords is refused by
name, since form 2 reaches the element through the point (or through the raw
`ElementSpec{:chromaticity_kick}(; form = 2)`). The stored spec of a form-1
point is the flat spec, bit for bit.

Without the explicit `{T}`, the element type is the promotion of the named
parameters (`xi`, `beta`, `alpha`, `zeta`, `eta`, `R`) over a `Float64` floor,
as the three linear maps promote through `_linear_map_eltype`: a `Dual` or
`Complex` chromaticity differentiates without the caller spelling the type.
Integers, rationals and `Float32` land on `Float64`; narrowing stays behind the
explicit `{T}` form or `numeric_type=T`. Extra keyword arguments are descriptive
metadata and take no part in the promotion. Until the 2026-10-18 comprehensive
audit this constructor hard-coded `Float64`, so `ChromaticityKickSpec(xi=(1.0 +
0.1im, 1.0), beta=(1.0, 1.0))` died with `InexactError: Float64(1.0 + 0.1im)`
while the kind's construction help promised the floor promotion (F-94).
"""
function ChromaticityKickSpec(; xi, beta=nothing, alpha=nothing, zeta=nothing,
                              eta=nothing, R=nothing, form=nothing, optics=nothing, numeric_type=nothing,
                              kwargs...)
    o = _resolve_optics_keywords("ChromaticityKickSpec", optics, (; beta, alpha, zeta, eta, R, form),
                                 _CHROMATICITY_OPTICS_DEFAULTS)
    T = something(numeric_type, _linear_map_eltype(xi, o.beta, o.alpha, o.zeta, o.eta, o.R))
    # The point goes through as itself when given (its form with it); the flat
    # keywords go through flattened, in form 1 as the resolver verified.
    spec = optics === nothing ?
        ChromaticityKickSpec{T}(; xi=xi, beta=o.beta, alpha=o.alpha, zeta=o.zeta, eta=o.eta, R=o.R, kwargs...) :
        ChromaticityKickSpec{T}(; xi=xi, optics=optics, kwargs...)
    return _floor_form(spec, numeric_type)
end

# The flat keywords' defaults, applied by `_resolve_optics_keywords` when no
# LinearOptics is given (beta has none: it is required).
const _CHROMATICITY_OPTICS_DEFAULTS = (beta=nothing, alpha=(0, 0, 0), zeta=(0, 0, 0, 0), eta=(0, 0, 0, 0), R=(0, 0, 0, 0))
function (::Type{ChromaticityKickSpec{T}})(;
                                          xi,
                                          beta=nothing,
                                          alpha=nothing,
                                          zeta=nothing,
                                          eta=nothing,
                                          R=nothing,
                                          form=nothing,
                                          optics=nothing,
                                          tracking_method=Symplectic6DMap(),
                                          kwargs...) where {T}
    o = _resolve_optics_keywords("ChromaticityKickSpec", optics, (; beta, alpha, zeta, eta, R, form),
                                 _CHROMATICITY_OPTICS_DEFAULTS)
    return ElementSpec{:chromaticity_kick}(_stamp_numeric_type!(
        _spec_params(;
            xi=_pair_tuple(xi, T),
            beta=_transverse_optics_tuple(o.beta, T, :beta),
            alpha=_transverse_optics_tuple(o.alpha, T, :alpha),
            zeta=_quad_tuple(o.zeta, T),
            eta=_quad_tuple(o.eta, T),
            R=_quad_tuple(o.R, T),
            form=o.form,
            tracking_method=tracking_method,
            kwargs...,
        ), T),
    )
end

# The three tuple coercions convert a number to `T` and keep a knob expression
# as given (`_as_number_or_expression`, design D10); at compile they see the
# resolved numbers, so the runtime kick is built as before.
_valid_chromaticity_length(key, n) = key === :xi ? n == 2 : n in (2, 3)
function _transverse_optics_tuple(values, ::Type{T}, name::Symbol) where {T}
    _valid_chromaticity_length(name, length(values)) ||
        throw(ArgumentError("$name must contain 2 or 3 values, got $(length(values))"))
    return ntuple(i -> _as_number_or_expression(T, values[i]), length(values))
end

# `T<:Number` rather than `T<:AbstractFloat`: a dual number is `<:Real` and a
# truncated power series is `<:Number`, so the tighter bound refuses a parameter
# derivative outright. Float64 still satisfies it, so nothing else changes.
"""
    ChromaticityKick{M,T}

Compiled runtime (`compile_runtime`) for `ElementSpec{:chromaticity_kick}`,
built by `ChromaticityKickSpec`. Inside the inverse of its `zeta`/`eta`/`R`
transforms, it rotates each transverse plane by the chromatic phase advance
`2pi * xi * pz` in Twiss-parameterized coordinates and advances `z` by
`2pi * (xi_x J_x + xi_y J_y)`, which closes the six-dimensional symplectic map.
The runtime layer is an implementation detail (AGENTS.md) and may change.
"""
struct ChromaticityKick{M<:AbstractTrackingMethod,T<:Number} <: AbstractTrackOp
    method::M
    xix::T
    xiy::T
    betx::T
    bety::T
    alfx::T
    alfy::T
    gamx::T
    gamy::T
    zeta::CrabDispersion{Symplectic6DMap,T}
    eta::MomentumDispersion{Symplectic6DMap,T}
    coupling::XYCoupling{Symplectic6DMap,T}
end

function _chromaticity_inputs(spec)
    # Declared defaults read from the schema (`_declared_param`), the required
    # pair refused by name when absent: a raw `ElementSpec{:chromaticity_kick}(;
    # xi, beta)` died on `alpha` with a KeyError until the 2026-10-18 audit (F-93).
    keys = (:xi, :beta, :alpha, :zeta, :eta, :R)
    return NamedTuple{keys}(map(k -> _declared_param(spec, k), keys))
end

function ChromaticityKick(spec::ElementSpec{:chromaticity_kick},
                          method::AbstractTrackingMethod=tracking_method(spec))
    # `numeric_type(spec)`, the one rule of every kind: the stored type of a
    # `ChromaticityKickSpec{T}`, else the Float64-floor promotion of the stored
    # parameters, so integer tuples through the flexible spec form promote to
    # a tracking type instead of dying in a Float64-vs-Int64 conversion
    # (2026-08-05 audit, U12-5).
    inputs = _chromaticity_inputs(spec)
    mode = _coupling_mode(_optics_form(_declared_param(spec, :form), "chromaticity_kick"))
    return _chromaticity_kick(numeric_type(spec), method, inputs, mode)
end

function _chromaticity_kick(::Type{T}, method, inputs, mode) where T
    (; xi, beta, alpha, zeta, eta, R) = inputs
    betx, bety = T(beta[1]), T(beta[2])
    alfx, alfy = T(alpha[1]), T(alpha[2])
    return ChromaticityKick(
        method,
        T(xi[1]), T(xi[2]),
        betx, bety,
        alfx, alfy,
        (one(T) + alfx * alfx) / betx,
        (one(T) + alfy * alfy) / bety,
        CrabDispersion(Symplectic6DMap(), _quad_tuple(zeta, T)...),
        MomentumDispersion(Symplectic6DMap(), _quad_tuple(eta, T)...),
        XYCoupling(_quad_tuple(R, T)..., mode),
    )
end

struct _TurnChromaticity{F}
    fields::F
end
# The raw form and a placement override bypass the friendly tuple checks.
# The map reads only two entries, so accepting an extra slot would hide
# a moving value. The optional third optics entry stays inert as documented.
function _turn_nominal_field(::ElementSpec{:chromaticity_kick}, key, v)
    value = _turn_nominal(v)
    if key in (:xi, :beta, :alpha) && _has_turn_value(v)
        _valid_chromaticity_length(key, length(value)) || throw(ArgumentError(
            "chromaticity_kick $key has $(length(value)) entries. Give two for xi and two or three for beta and alpha."))
    end
    return value
end
function _turn_realiser(row, spec::ElementSpec{:chromaticity_kick}, base, reference_program, circumference)
    return _TurnChromaticity(map(xs -> _turn_fields!(row, xs), _chromaticity_inputs(spec)))
end
function _check_turn_chromaticity(k)
    isfinite(k.gamx) && isfinite(k.gamy) || throw(ArgumentError(
        "chromaticity_kick beta and alpha give a non-finite transverse gamma"))
    _check_turn_coupling(k.coupling)
    return k
end
function _turn_base(::ElementSpec{:chromaticity_kick}, k::ChromaticityKick)
    all(isfinite, (k.xix, k.xiy, k.betx, k.bety, k.alfx, k.alfy)) ||
        throw(ArgumentError("chromaticity_kick requires finite xi, beta and alpha"))
    _check_turn_coefficients(k.zeta, _CRAB_DISPERSION_OBJECT_KEYS)
    _check_turn_coefficients(k.eta, _MOMENTUM_DISPERSION_OBJECT_KEYS)
    return _check_turn_chromaticity(k)
end
function (f::_TurnChromaticity)(b::ChromaticityKick{M,T}, ref) where {M,T}
    fields = map(values(f.fields), keys(f.fields)) do xs, key
        map(x -> _turn_number(T, x, key), xs)
    end
    inputs = NamedTuple{keys(f.fields)}(fields)
    return _check_turn_chromaticity(_chromaticity_kick(T, b.method, inputs, b.coupling.mode))
end

@inline function track_particle(::Symplectic6DMap, elem::ChromaticityKick, x, px, y, py, z, pz)
    x, px, y, py, z, pz = _inverse(elem.zeta, x, px, y, py, z, pz)
    x, px, y, py, z, pz = _inverse(elem.eta, x, px, y, py, z, pz)
    x, px, y, py, z, pz = _inverse(elem.coupling, x, px, y, py, z, pz)

    x0, px0, y0, py0 = x, px, y, py
    # `R(TWOPI)` and `R(0.5)`, not the bare Float64 constant and literal. Both
    # promote the whole kernel: a `ChromaticityKick{...,Float32}` fed Float32
    # coordinates returned all-Float64 output, so the struct's `T` was honoured
    # for storage and discarded in the arithmetic -- on a CUDA-reachable path,
    # in an element that declares the backend-consistency contract. Its
    # siblings in this region do it correctly (`ThinCrabCavity` writes
    # `T(2)*T(pi)/...`, `LorentzBoost` uses `one(pz0)` idioms), so the standard
    # is the region's own (2026-08-05_b audit, U16-8).
    #
    # `real(...)` on the coordinate rather than the element type: the
    # coordinate is what the arithmetic is in, and a complex-step sweep passes
    # a Complex pz through here, where a real constant must stay real.
    R = real(typeof(pz))
    μx = R(TWOPI) * elem.xix * pz
    cx = cos(μx)
    sx = sin(μx)
    x = x0 * (cx + elem.alfx * sx) + px0 * elem.betx * sx
    px = -x0 * sx * elem.gamx + px0 * (cx - elem.alfx * sx)

    μy = R(TWOPI) * elem.xiy * pz
    cy = cos(μy)
    sy = sin(μy)
    y = y0 * (cy + elem.alfy * sy) + py0 * elem.bety * sy
    py = -y0 * sy * elem.gamy + py0 * (cy - elem.alfy * sy)

    Jx = R(0.5) * (elem.gamx * x0 * x0 + 2 * elem.alfx * x0 * px0 + elem.betx * px0 * px0)
    Jy = R(0.5) * (elem.gamy * y0 * y0 + 2 * elem.alfy * y0 * py0 + elem.bety * py0 * py0)
    z += R(TWOPI) * (elem.xix * Jx + elem.xiy * Jy)

    x, px, y, py, z, pz = elem.coupling(x, px, y, py, z, pz)
    x, px, y, py, z, pz = elem.eta(x, px, y, py, z, pz)
    return elem.zeta(x, px, y, py, z, pz)
end

@inline (elem::ChromaticityKick)(x, px, y, py, z, pz) =
    track_particle(elem.method, elem, x, px, y, py, z, pz)

function _pair_tuple(values, ::Type{T}) where {T}
    _valid_chromaticity_length(:xi, length(values)) ||
        throw(ArgumentError("expected 2 values, got $(length(values))"))
    return (_as_number_or_expression(T, values[1]), _as_number_or_expression(T, values[2]))
end

function _quad_tuple(values, ::Type{T}) where {T}
    length(values) == 4 || throw(ArgumentError("expected 4 values, got $(length(values))"))
    return ntuple(i -> _as_number_or_expression(T, values[i]), 4)
end

@inline function _inverse(elem::CrabDispersion, x0, px0, y0, py0, z0, pz0)
    pz1 = pz0 - elem.zeta2 * x0 + elem.zeta1 * px0 - elem.zeta4 * y0 + elem.zeta3 * py0
    x1 = x0 - elem.zeta1 * z0
    px1 = px0 - elem.zeta2 * z0
    y1 = y0 - elem.zeta3 * z0
    py1 = py0 - elem.zeta4 * z0
    return x1, px1, y1, py1, z0, pz1
end

@inline function _inverse(elem::MomentumDispersion, x0, px0, y0, py0, z0, pz0)
    z1 = z0 + elem.eta2 * x0 - elem.eta1 * px0 + elem.eta4 * y0 - elem.eta3 * py0
    x1 = x0 - elem.eta1 * pz0
    px1 = px0 - elem.eta2 * pz0
    y1 = y0 - elem.eta3 * pz0
    py1 = py0 - elem.eta4 * pz0
    return x1, px1, y1, py1, z1, pz0
end

@inline function _inverse(elem::XYCoupling, x0, px0, y0, py0, z0, pz0)
    if elem.mode == XY_MODEA
        return _inverse_xy_modea(elem, x0, px0, y0, py0, z0, pz0)
    end
    return _inverse_xy_modeb(elem, x0, px0, y0, py0, z0, pz0)
end

@inline function _inverse_xy_modea(elem::XYCoupling, x0, px0, y0, py0, z0, pz0)
    g = inv(sqrt(1 + elem.r1 * elem.r4 - elem.r2 * elem.r3))
    x1 = g * (x0 - elem.r4 * y0 + elem.r2 * py0)
    px1 = g * (px0 + elem.r3 * y0 - elem.r1 * py0)
    y1 = g * (elem.r1 * x0 + elem.r2 * px0 + y0)
    py1 = g * (elem.r3 * x0 + elem.r4 * px0 + py0)
    return x1, px1, y1, py1, z0, pz0
end

@inline function _inverse_xy_modeb(elem::XYCoupling, x0, px0, y0, py0, z0, pz0)
    g = inv(sqrt(1 + elem.r1 * elem.r4 - elem.r2 * elem.r3))
    x1 = g * (y0 + elem.r1 * x0 + elem.r2 * px0)
    px1 = g * (py0 + elem.r3 * x0 + elem.r4 * px0)
    y1 = g * (x0 - elem.r4 * y0 + elem.r2 * py0)
    py1 = g * (px0 + elem.r3 * y0 - elem.r1 * py0)
    return x1, px1, y1, py1, z0, pz0
end

@element_spec begin
    kind = :chromaticity_kick
    spec_type = ElementSpec{:chromaticity_kick}
    friendly_constructor = ChromaticityKickSpec
    runtime_type = ChromaticityKick
    description = "Flexible chromaticity kick specification."
    keywords = [:thin_element, :coordinate_transform]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        xi=ParamMeta(type=Tuple{Vararg{Real}}, required=true, meaning="horizontal and vertical chromaticities"),
        beta=ParamMeta(type=Tuple{Vararg{Real}}, required=true, meaning="two- or three-plane beta functions; only horizontal and vertical values are used"),
        alpha=ParamMeta(type=Tuple{Vararg{Real}}, default=(0, 0, 0), meaning="two- or three-plane alpha functions; only horizontal and vertical values are used"),
        zeta=ParamMeta(type=Tuple{Vararg{Real}}, default=(0, 0, 0, 0), meaning="crab dispersion coefficients (zeta1..zeta4), removed before the kick and restored after it. " * _CANONICAL_DISPERSION_NOTE),
        eta=ParamMeta(type=Tuple{Vararg{Real}}, default=(0, 0, 0, 0), meaning="momentum dispersion coefficients (eta1..eta4), removed before the kick and restored after it. " * _CANONICAL_DISPERSION_NOTE),
        R=ParamMeta(type=Tuple{Vararg{Real}}, default=(0, 0, 0, 0), meaning="x-y coupling coefficients (r1, r2, r3, r4): the Edwards-Teng matrix R of XYCouplingSpec, applied in the Edwards-Teng form `form` (1, XY_MODEA, unless a LinearOptics point in form 2 set form=2) with lambda = 1/sqrt(1 + det R), removed before the kick and restored after it; the same R as Beam's coupling, NOT Linear6DSpec's block R1/R2 (C = adj(R)/sqrt(1 + det R))"),
        form=ParamMeta(type=Integer, default=1, alternatives=(1, 2), meaning="Edwards-Teng form in which R is applied: 1 (XY_MODEA, the V1 normalizer) or 2 (XY_MODEB, V2). Set from the LinearOptics point given as optics (its twiss.form); the flat keywords couple in form 1 and refuse form=2 by name, and the raw ElementSpec{:chromaticity_kick}(; form=2) spells it directly (design docs/design/linear_optics.md, D11)"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,
    )
    example = ChromaticityKickSpec(xi=(1.0, 1.0), beta=(1.0, 1.0))
    construction_help = "Friendly constructor, recommended form (design D15): ChromaticityKickSpec{T}(; xi, optics=o::LinearOptics, kwargs...) taking beta, alpha, zeta, eta, R and the form from the point (the flat optics keywords are refused beside optics). Flat form, the stored representation: ChromaticityKickSpec{T}(; xi, beta, alpha=(0,0,0), zeta=(0,0,0,0), eta=(0,0,0,0), R=(0,0,0,0), form=1, tracking_method=Symplectic6DMap(), kwargs...). beta and alpha accept two or three values; only the transverse pair is used. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form ChromaticityKickSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line. Form 2 reaches the kick through a LinearOptics point in form 2 (optics=LinearOptics(; ..., form=2)); form=2 beside the flat keywords is refused by name, and the raw ElementSpec{:chromaticity_kick}(; form=2) spells it directly."
end
