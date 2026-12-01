export CorrectorSpec, Corrector, RFCavitySpec, RFCavity, CrabCavitySpec, CrabCavity

# PTC-compatible, distributed maps in the path-length/momentum pair. These
# deliberately do not change the localized ThinRFCavity/ThinCrabCavity models.
# Derivation and the source-version boundary: docs/theory/ptc_finite_length_elements.md.

"""
    CorrectorSpec(; L=0, hkick=0, vkick=0, nst=1, integrator_order=2, kwargs...)
    CorrectorSpec{T}(; ...)

A straight steering magnet with integrated canonical kicks `hkick`, `vkick`.
The field is distributed uniformly over `L`; the exact drift and magnetic
kick are split with the same method-2 or method-4 coefficients as PTC MODEL=1.
`L=0` is a single integrated kick. The sign is `Δpx=+hkick`, `Δpy=+vkick`.
`numeric_type=T` selects the typed form. Placement keywords are the standard
element placement parameters. See docs/theory/ptc_finite_length_elements.md §2.
"""
abstract type CorrectorSpec{T} end

function CorrectorSpec(; numeric_type=nothing, kwargs...)
    numeric_type === nothing || return CorrectorSpec{numeric_type}(; kwargs...)
    return ElementSpec{:corrector}(_spec_params(; kwargs...))
end
(::Type{CorrectorSpec{T}})(; kwargs...) where {T} =
    ElementSpec{:corrector}(_typed_spec_params(T; kwargs...))

"""
    RFCavitySpec(; frequency, strength, L=0, phase=0, beta0=1,
                  cavity_totalpath=true, nst=1, integrator_order=2, kwargs...)
    RFCavitySpec{T}(; ...)

A uniformly distributed RF momentum-kick model in `(z,δ)`, matching PTC
`TIME=false`, `piotr_freq=true`, `EXACT=true`, `MODEL=1`, with fringes and
radial Bessel terms disabled. It is a separate model from `ThinRFCavitySpec`'s
localized, exactly energy-normalized kick. `strength` is the integrated
dimensionless momentum kick per unit sine, `frequency` is Hz, and `phase` is
radians. The local phase is `k*(z + L/2 - s) + phase`, `k=2πf/(β₀c)`;
`cavity_totalpath=false` removes the `L/2-s` reference-phase advance.
`beta0` sets that frequency conversion, not a hidden energy conversion.
`L=0` is the corresponding canonical momentum kick. `numeric_type=T` selects
the typed form. Tracking derivation: docs/theory/ptc_finite_length_elements.md §3.
"""
abstract type RFCavitySpec{T} end

function RFCavitySpec(; numeric_type=nothing, kwargs...)
    numeric_type === nothing || return RFCavitySpec{numeric_type}(; kwargs...)
    return ElementSpec{:rf_cavity}(_spec_params(; kwargs...))
end
(::Type{RFCavitySpec{T}})(; kwargs...) where {T} =
    ElementSpec{:rf_cavity}(_typed_spec_params(T; kwargs...))

"""
    CrabCavitySpec(; frequency, strengthX=0, strengthY=0, L=0, phase=0,
                    beta0=1, cavity_totalpath=true, nst=1, integrator_order=2,
                    kwargs...)
    CrabCavitySpec{T}(; ...)

A uniformly distributed, single-frequency transverse RF dipole with its
canonical longitudinal kick, in PTC's `TIME=false` model. `strengthX` and
`strengthY` are integrated dimensionless transverse kick amplitudes:
`Δpx = strengthX*sin(θ)`, `Δpy = strengthY*sin(θ)`, and
`Δδ = k*(strengthX*x + strengthY*y)*cos(θ)` for its zero-length limit.
These are not `ThinCrabCavitySpec`'s gradient tuples. Frequency, phase,
`beta0`, `cavity_totalpath`, integration and typed forms follow
`RFCavitySpec`. Tracking derivation, including the MAD-X finite-length voltage
normalization: docs/theory/ptc_finite_length_elements.md §4.
"""
abstract type CrabCavitySpec{T} end

function CrabCavitySpec(; numeric_type=nothing, kwargs...)
    numeric_type === nothing || return CrabCavitySpec{numeric_type}(; kwargs...)
    return ElementSpec{:crab_cavity}(_spec_params(; kwargs...))
end
(::Type{CrabCavitySpec{T}})(; kwargs...) where {T} =
    ElementSpec{:crab_cavity}(_typed_spec_params(T; kwargs...))

"""Runtime uniformly distributed steering magnet; constructed by `compile_runtime`."""
struct Corrector{M<:AbstractTrackingMethod,T<:Number} <: AbstractTrackOp
    method::M
    L::T
    hkick::T
    vkick::T
    nst::Int
    integrator_order::Int
end

"""Runtime distributed longitudinal RF cavity in the path-length/momentum pair."""
struct RFCavity{M<:AbstractTrackingMethod,T<:Number} <: AbstractTrackOp
    method::M
    L::T
    frequency::T
    strength::T
    phase::T
    beta0::T
    k::T
    cavity_totalpath::Bool
    nst::Int
    integrator_order::Int
end

"""Runtime distributed RF dipole with its coupled longitudinal kick."""
struct CrabCavity{M<:AbstractTrackingMethod,T<:Number} <: AbstractTrackOp
    method::M
    L::T
    frequency::T
    strengthX::T
    strengthY::T
    phase::T
    beta0::T
    k::T
    cavity_totalpath::Bool
    nst::Int
    integrator_order::Int
end

function _ptc_split_parameters(spec, ::Type{T}) where {T}
    L = T(getparam(spec, :L, 0))
    isfinite(L) && real(L) >= 0 || throw(ArgumentError(
        "$(kind(spec)): L must be finite and nonnegative"))
    nst = getparam(spec, :nst, 1)
    nst isa Integer && !(nst isa Bool) && nst > 0 || throw(ArgumentError(
        "$(kind(spec)): nst must be a positive integer"))
    order = getparam(spec, :integrator_order, 2)
    order isa Integer && !(order isa Bool) && order in LATTICE_INTEGRATOR_ORDERS ||
        throw(ArgumentError("$(kind(spec)): integrator_order must be 2 or 4"))
    return L, Int(nst), Int(order)
end

function _ptc_finite_parameter(spec, key, ::Type{T}, default=0) where {T}
    value = T(getparam(spec, key, default))
    isfinite(value) || throw(ArgumentError("$(kind(spec)): $(key) must be finite"))
    return value
end

function _ptc_cavity_parameters(spec, ::Type{T}) where {T}
    L, nst, order = _ptc_split_parameters(spec, T)
    frequency = T(param(spec, :frequency))
    isfinite(frequency) && real(frequency) >= 0 || throw(ArgumentError(
        "$(kind(spec)): frequency must be finite and nonnegative"))
    phase = _ptc_finite_parameter(spec, :phase, T)
    beta0 = _ptc_finite_parameter(spec, :beta0, T, 1)
    0 < real(beta0) <= 1 || throw(ArgumentError("$(kind(spec)): beta0 must lie in (0,1]"))
    totalpath = getparam(spec, :cavity_totalpath, true)
    totalpath isa Bool || throw(ArgumentError("$(kind(spec)): cavity_totalpath must be Bool"))
    k = T(2) * T(pi) * frequency / (T(CLIGHT) * beta0)
    return L, frequency, phase, beta0, k, totalpath, nst, order
end

function Corrector(spec::ElementSpec{:corrector},
                   method::AbstractTrackingMethod=tracking_method(spec))
    T = numeric_type(spec)
    L, nst, order = _ptc_split_parameters(spec, T)
    return Corrector(method, L, _ptc_finite_parameter(spec, :hkick, T),
                     _ptc_finite_parameter(spec, :vkick, T), nst, order)
end

function RFCavity(spec::ElementSpec{:rf_cavity},
                  method::AbstractTrackingMethod=tracking_method(spec))
    T = numeric_type(spec)
    L, frequency, phase, beta0, k, totalpath, nst, order = _ptc_cavity_parameters(spec, T)
    strength = T(param(spec, :strength))
    isfinite(strength) || throw(ArgumentError("rf_cavity: strength must be finite"))
    return RFCavity(method, L, frequency, strength, phase, beta0,
                    k, totalpath, nst, order)
end

function CrabCavity(spec::ElementSpec{:crab_cavity},
                    method::AbstractTrackingMethod=tracking_method(spec))
    T = numeric_type(spec)
    L, frequency, phase, beta0, k, totalpath, nst, order = _ptc_cavity_parameters(spec, T)
    return CrabCavity(method, L, frequency, _ptc_finite_parameter(spec, :strengthX, T),
                      _ptc_finite_parameter(spec, :strengthY, T), phase, beta0,
                      k, totalpath, nst, order)
end

@inline function _ptc_body_kick(op::Corrector, fraction, s, x, px, y, py, z, pz)
    return x, px + fraction * op.hkick, y, py + fraction * op.vkick, z, pz
end

@inline _ptc_body_phase(op, s, z) =
    op.k * (z + (op.cavity_totalpath ? op.L / 2 - s : zero(s))) + op.phase

@inline function _ptc_body_kick(op::RFCavity, fraction, s, x, px, y, py, z, pz)
    return x, px, y, py, z, pz + fraction * op.strength * sin(_ptc_body_phase(op, s, z))
end

@inline function _ptc_body_kick(op::CrabCavity, fraction, s, x, px, y, py, z, pz)
    sn, cs = sincos(_ptc_body_phase(op, s, z))
    return x, px + fraction * op.strengthX * sn,
           y, py + fraction * op.strengthY * sn,
           z, pz + fraction * op.k * (op.strengthX * x + op.strengthY * y) * cs
end

# The numerical stages are shared by the three new kinds. `fraction` is the
# fraction of the INTEGRATED field, not of a density that would divide by zero
# in a zero-length corrector or cavity. The drift is the same exact map the
# existing magnetic element family uses. `s` is a local reference clock: only
# the distributed RF phase consumes it; no particle or turn state is retained.
@inline function _ptc_split_track(op, x, px, y, py, z, pz)
    T = typeof(op.L)
    iszero(op.L) && return _ptc_body_kick(op, one(T), zero(T), x, px, y, py, z, pz)
    ds = op.L / op.nst
    fraction = one(T) / op.nst
    s = zero(T)
    if op.integrator_order == 2
        half = ds / 2
        for _ in 1:op.nst
            x, px, y, py, z, pz = _lattice_drift(Val(false), zero(T), half, x, px, y, py, z, pz)
            s += half
            x, px, y, py, z, pz = _ptc_body_kick(op, fraction, s, x, px, y, py, z, pz)
            x, px, y, py, z, pz = _lattice_drift(Val(false), zero(T), half, x, px, y, py, z, pz)
            s += half
        end
    else
        d1 = ds * T(_FR_D1); d2 = ds * T(_FR_D2)
        f1 = fraction * T(_FR_K1); f2 = fraction * T(_FR_K2)
        for _ in 1:op.nst
            x, px, y, py, z, pz = _lattice_drift(Val(false), zero(T), d1, x, px, y, py, z, pz)
            s += d1
            x, px, y, py, z, pz = _ptc_body_kick(op, f1, s, x, px, y, py, z, pz)
            x, px, y, py, z, pz = _lattice_drift(Val(false), zero(T), d2, x, px, y, py, z, pz)
            s += d2
            x, px, y, py, z, pz = _ptc_body_kick(op, f2, s, x, px, y, py, z, pz)
            x, px, y, py, z, pz = _lattice_drift(Val(false), zero(T), d2, x, px, y, py, z, pz)
            s += d2
            x, px, y, py, z, pz = _ptc_body_kick(op, f1, s, x, px, y, py, z, pz)
            x, px, y, py, z, pz = _lattice_drift(Val(false), zero(T), d1, x, px, y, py, z, pz)
            s += d1
        end
    end
    return x, px, y, py, z, pz
end

@inline track_particle(::Symplectic6DMap, op::Union{Corrector,RFCavity,CrabCavity},
                        x, px, y, py, z, pz) = _ptc_split_track(op, x, px, y, py, z, pz)
@inline (op::Union{Corrector,RFCavity,CrabCavity})(x, px, y, py, z, pz) =
    track_particle(op.method, op, x, px, y, py, z, pz)

function _cross_backend_rounding(op::Corrector)
    iszero(op.L) && return _rounding_class(untouched=(:x, :y, :z, :pz),
        bitwise=(:px, :py), why="one integrated steering addition in each momentum")
    return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=64,
        why="exact square-root drifts composed with distributed steering; fused products can round differently")
end

function _cross_backend_rounding(op::RFCavity)
    iszero(op.L) && return _rounding_class(untouched=(:x, :px, :y, :py, :z),
        ulp=(:pz,), ulp_bound=8, why="one sinusoidal momentum kick and its phase products")
    return _rounding_class(untouched=(:px, :py), ulp=(:x, :y, :z, :pz), ulp_bound=64,
        why="distributed sinusoidal kicks, square-root drifts and accumulated local reference phase")
end

function _cross_backend_rounding(op::CrabCavity)
    iszero(op.L) && return _rounding_class(untouched=(:x, :y, :z),
        ulp=(:px, :py, :pz), ulp_bound=16,
        why="sin/cos RF dipole kick and its coupled longitudinal products")
    return _rounding_class(ulp=_COORDINATE_NAMES, ulp_bound=128,
        why="distributed coupled RF dipole kicks, square-root drifts and local reference phase")
end

const _PTC_SPLIT_SCHEMA = (
    L=ParamMeta(type=Real, default=0, unit="m", meaning="nonnegative physical length; the integrated field is uniformly distributed, with a single canonical kick at L=0"),
    nst=ParamMeta(type=Integer, default=1, meaning="positive number of distributed-field integration slices; inactive in the exact L=0 kick limit"),
    integrator_order=ParamMeta(type=Integer, default=2, alternatives=(2, 4), meaning="PTC MODEL=1 splitting order: 2 is symmetric drift-kick-drift; 4 uses PTC's Forest-Ruth coefficients; inactive at L=0"),
    tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
)

const _PTC_CAVITY_SCHEMA = (
    frequency=ParamMeta(type=Real, required=true, unit="Hz", meaning="nonnegative RF frequency; k=2π frequency/(beta0 c), PTC TIME=false with piotr_freq=true"),
    phase=ParamMeta(type=Real, default=0, unit="rad", meaning="additive RF phase at the reference cavity centre; kick argument k*(z+L/2-s)+phase with cavity_totalpath=true, k*z+phase otherwise"),
    beta0=ParamMeta(type=Real, default=1, meaning="reference speed divided by c, in (0,1]; converts laboratory RF frequency to the PTC TIME=false wave number"),
    cavity_totalpath=ParamMeta(type=Bool, default=true, meaning="advance the RF phase with the actual local reference path through the finite cavity, centred at L/2; false models PTC no_cavity_totalpath=1; inactive at L=0 or when method 2 with nst=1 samples only the centre"),
)

const _PTC_ELEMENT_PLACEMENT_HELP = " Placement: x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx), and name. numeric_type=T selects Spec{T}; untyped specs promote over Float64, typed specs compile in T. Invalid length, nonfinite fields, nst and integrator_order are refused at compile_runtime. Tracking theory: docs/theory/ptc_finite_length_elements.md."

@element_spec begin
    kind = :corrector
    spec_type = ElementSpec{:corrector}
    friendly_constructor = CorrectorSpec
    runtime_type = Corrector
    description = "Finite-length steering magnet with uniformly distributed integrated horizontal and vertical kicks."
    keywords = [:lattice_magnet, :thick_element]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, SymplecticityContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        hkick=ParamMeta(type=Real, default=0, unit="rad", meaning="integrated canonical horizontal steering kick Δpx=+hkick, independent of L"),
        vkick=ParamMeta(type=Real, default=0, unit="rad", meaning="integrated canonical vertical steering kick Δpy=+vkick, independent of L"),
        _PTC_SPLIT_SCHEMA...,
        _PLACEMENT_PARAMS...,
    )
    example = CorrectorSpec(L=0.3, hkick=0.002, vkick=-0.001, nst=2)
    construction_help = "CorrectorSpec(; L=0, hkick=0, vkick=0, nst=1, integrator_order=2, tracking_method=Symplectic6DMap(), kwargs...), or CorrectorSpec{T}(; ...)." * _PTC_ELEMENT_PLACEMENT_HELP
end

@element_spec begin
    kind = :rf_cavity
    spec_type = ElementSpec{:rf_cavity}
    friendly_constructor = RFCavitySpec
    runtime_type = RFCavity
    description = "Finite-length distributed longitudinal RF momentum kick in PTC's exact TIME=false model."
    keywords = [:harmonic, :thick_element]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, SymplecticityContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        strength=ParamMeta(type=Real, required=true, meaning="integrated dimensionless canonical momentum kick per unit sin; source voltage, charge and phase conventions must be converted explicitly"),
        _PTC_CAVITY_SCHEMA...,
        _PTC_SPLIT_SCHEMA...,
        _PLACEMENT_PARAMS...,
    )
    example = RFCavitySpec(L=0.6, frequency=197.0e6, strength=0.003, phase=0.2, beta0=0.95, nst=2)
    construction_help = "RFCavitySpec(; L=0, frequency, strength, phase=0, beta0=1, cavity_totalpath=true, nst=1, integrator_order=2, tracking_method=Symplectic6DMap(), kwargs...), or RFCavitySpec{T}(; ...). No fringe fields, radial Bessel terms, radiation or reference-energy change." * _PTC_ELEMENT_PLACEMENT_HELP
end

@element_spec begin
    kind = :crab_cavity
    spec_type = ElementSpec{:crab_cavity}
    friendly_constructor = CrabCavitySpec
    runtime_type = CrabCavity
    description = "Finite-length distributed transverse RF dipole with the canonical coupled longitudinal kick."
    keywords = [:crab_cavity, :harmonic, :thick_element]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, SymplecticityContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        strengthX=ParamMeta(type=Real, default=0, meaning="integrated dimensionless horizontal sinusoidal kick amplitude Δpx=strengthX sinθ; differs from ThinCrabCavitySpec's gradient tuple"),
        strengthY=ParamMeta(type=Real, default=0, meaning="integrated dimensionless vertical sinusoidal kick amplitude Δpy=strengthY sinθ; longitudinal kick is k*(strengthX*x+strengthY*y) cosθ"),
        _PTC_CAVITY_SCHEMA...,
        _PTC_SPLIT_SCHEMA...,
        _PLACEMENT_PARAMS...,
    )
    example = CrabCavitySpec(L=0.6, frequency=197.0e6, strengthX=0.002, strengthY=-0.001,
                            phase=0.2, beta0=0.95, nst=2)
    construction_help = "CrabCavitySpec(; L=0, frequency, strengthX=0, strengthY=0, phase=0, beta0=1, cavity_totalpath=true, nst=1, integrator_order=2, tracking_method=Symplectic6DMap(), kwargs...), or CrabCavitySpec{T}(; ...). Single frequency, no fringe fields, radial Bessel terms, radiation or reference-energy change." * _PTC_ELEMENT_PLACEMENT_HELP
end
