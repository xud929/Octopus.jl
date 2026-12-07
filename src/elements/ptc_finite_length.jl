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
    RFCavitySpec(; frequency, strength, gamma0, L=0, phase=0,
                  cavity_totalpath=true, nst=1, integrator_order=2, kwargs...)
    RFCavitySpec(; frequency, strength, reference=ReferenceParticle(...), ...)
    RFCavitySpec{T}(; ...)

A uniformly distributed RF momentum-kick model in `(z,δ)`, matching PTC
`TIME=false`, `piotr_freq=true`, `EXACT=true`, `MODEL=1`, with fringes and
radial Bessel terms disabled. It is a separate model from `ThinRFCavitySpec`'s
localized, exactly energy-normalized kick. `strength` is the integrated
dimensionless momentum kick per unit sine, `frequency` is Hz, and `phase` is
radians. The local phase is `k*(z + L/2 - s) + phase`, `k=2πf/(β₀c)`;
`cavity_totalpath=false` removes the `L/2-s` reference-phase advance.
`L=0` is the corresponding canonical momentum kick. `numeric_type=T` selects
the typed form. Tracking derivation: docs/theory/ptc_finite_length_elements.md §3.

The reference is ONE input, `gamma0` (finite and above 1), or
`reference = ReferenceParticle(; charge, mc2, E0 | p0c)`, whose `gamma0` is
stored: `beta0 = sqrt((gamma0 - 1)(gamma0 + 1))/gamma0` is derived from it at
compile and sets the frequency conversion `k`, not a hidden energy conversion
(the thin cavities' rule, owner decision 4, applied to these kinds by the
owner's decision of 2026-12-05). Neither given is the PHYSICAL-INPUT form, as
the thin cavities' `voltage` alone is (the owner's answer 4 of 2026-12-06,
plan step 5b): no `gamma0` is stored, and the compile takes it from the
reference in scope, the executing beam's current reference under
`execute!(task, beam)` (a task recompiles the line when the beam's reference
moves) or `compile_runtime(spec; reference = ReferenceParticle(...))`, refused
by name without either; a cavity that stores `gamma0` refuses that keyword.
$(_REFERENCE_KEY_NOTHING_RULE)
The form is refused by name beside a `ReferenceRamp` and downstream of a
`ThinAcceleratingCavitySpec`, where the beam's reference is not the local one;
give `reference` there (the ramp's own reference, so `gamma0` follows its
knob). A declared `gamma0` is a link of the line's reference chain, as a thin
ring cavity's is (plan step 6, the owner's answer 7 of 2026-12-07): downstream
of an accelerating cavity, or beside another cavity declaring another
reference, it is refused by name unless it matches the local reference; beside
a `ReferenceRamp` it must be a knob expression reading the ramp's knob (the
`reference = ref` spelling, `ref` the ramp's reference), a plain number or
another knob's expression refused by name. `beta0` is no input: given alone, beside
`gamma0`, or stored by any route (the flexible form, an assignment or
placement override, `with_overrides`, a snapshot), it is refused by name with
the `gamma0` that replaces it, before anything is built; a reference at rest
(`gamma0 = 1`), below it, or non-finite is refused by name here (a number) and
at compile (a knob expression, resolved there).
"""
abstract type RFCavitySpec{T} end

# `beta0` is declared (and refused first thing, by `_ptc_cavity_reference`) so
# the removed keyword is visible to reflection: the suite's tripwire of the one
# table of removed stored keys derives its rows from the keywords a constructor
# declares and refuses ("Removed stored keys: ...", test/suite/lattice_machine.jl).
function RFCavitySpec(; numeric_type=nothing, beta0=_NOT_GIVEN, kwargs...)
    numeric_type === nothing || return RFCavitySpec{numeric_type}(; beta0=beta0, kwargs...)
    return ElementSpec{:rf_cavity}(_spec_params(; _ptc_cavity_reference("RFCavitySpec"; beta0=beta0, kwargs...)...))
end
(::Type{RFCavitySpec{T}})(; beta0=_NOT_GIVEN, kwargs...) where {T} =
    ElementSpec{:rf_cavity}(_typed_spec_params(T; _ptc_cavity_reference("RFCavitySpec{$(T)}"; beta0=beta0, kwargs...)...))

"""
    CrabCavitySpec(; frequency, gamma0, strengthX=0, strengthY=0, L=0, phase=0,
                    cavity_totalpath=true, nst=1, integrator_order=2,
                    kwargs...)
    CrabCavitySpec(; frequency, reference=ReferenceParticle(...), ...)
    CrabCavitySpec{T}(; ...)

A uniformly distributed, single-frequency transverse RF dipole with its
canonical longitudinal kick, in PTC's `TIME=false` model. `strengthX` and
`strengthY` are integrated dimensionless transverse kick amplitudes:
`Δpx = strengthX*sin(θ)`, `Δpy = strengthY*sin(θ)`, and
`Δδ = k*(strengthX*x + strengthY*y)*cos(θ)` for its zero-length limit.
These are not `ThinCrabCavitySpec`'s gradient tuples. Frequency, phase, the
ONE reference input `gamma0` (or `reference`; `beta0` derived at compile and
refused by name as an input; its physical-input form, the reference chain and
the `ReferenceRamp` checks), `cavity_totalpath`, integration and typed forms
follow `RFCavitySpec`. $(_REFERENCE_KEY_NOTHING_RULE) Tracking derivation,
including the MAD-X finite-length voltage normalization:
docs/theory/ptc_finite_length_elements.md §4.
"""
abstract type CrabCavitySpec{T} end

# `beta0` is declared (and refused first thing, by `_ptc_cavity_reference`) so
# the removed keyword is visible to reflection: the suite's tripwire of the one
# table of removed stored keys derives its rows from the keywords a constructor
# declares and refuses ("Removed stored keys: ...", test/suite/lattice_machine.jl).
function CrabCavitySpec(; numeric_type=nothing, beta0=_NOT_GIVEN, kwargs...)
    numeric_type === nothing || return CrabCavitySpec{numeric_type}(; beta0=beta0, kwargs...)
    return ElementSpec{:crab_cavity}(_spec_params(; _ptc_cavity_reference("CrabCavitySpec"; beta0=beta0, kwargs...)...))
end
(::Type{CrabCavitySpec{T}})(; beta0=_NOT_GIVEN, kwargs...) where {T} =
    ElementSpec{:crab_cavity}(_typed_spec_params(T; _ptc_cavity_reference("CrabCavitySpec{$(T)}"; beta0=beta0, kwargs...)...))

# ---------------------------------------------------------------------------
# ONE reference input for the PTC finite-length cavities (the owner's decision
# of 2026-12-05, "the same rule" as the thin cavities' decision 4): `gamma0`,
# or `reference = ReferenceParticle(...)` folded to its `gamma0` at the
# friendly constructor, and `beta0` derived at compile (`_ptc_cavity_parameters`,
# through `_beta_from_gamma`, the thin cavities' derivation and refusals).
# `beta0` -- the spelling these kinds took until the hygiene batch, default 1 --
# is refused by name, with the `gamma0` that replaces it written out, on EVERY
# route into the stored parameters, before anything is built:
#   * the friendly constructors, untyped and `{T}` (`_ptc_cavity_reference`);
#   * every other route into a stored parameter or an override -- the flexible
#     form `ElementSpec{kind}(...)` (the snapshot reader's element tables,
#     `resolve_knobs` rebuilds and the class form build through it), an
#     assignment, a placement override, `with_overrides`, `set_param!`, a
#     `LineEntry`'s overrides, the snapshot reader's element tables and member
#     overrides, the writer and the compile -- through the one table of removed
#     stored keys, `_REMOVED_STORED_KEYS` (src/knowledge/Knowledge.jl), where
#     `beta0` is registered below for each kind with this batch's stamp.
# ---------------------------------------------------------------------------
const _PTC_ONE_REFERENCE_KINDS = (:rf_cavity, :crab_cavity)

_ptc_cavity_constructor(kind::Symbol) = kind === :rf_cavity ? "RFCavitySpec" : "CrabCavitySpec"

# The replacement written out for a removed `beta0`: the value the given
# `gamma0` or `beta0` implies (`_replacement_gamma0`, the thin cavities'
# arithmetic); `beta0 = 1`, the old default, is the ultra-relativistic limit no
# finite reference reaches, so the remedy names the beam's gamma0 instead, or
# the physical-input form that takes it (plan step 5b).
function _ptc_replacement_gamma0(beta0, gamma0)
    (!_given(gamma0) && beta0 isa Real && !(beta0 isa Bool) && beta0 == 1) &&
        return "<the beam's Lorentz factor> (beta0 = 1 is the ultra-relativistic limit, which no finite " *
               "reference reaches; from gamma0 = 1e8 on the derived beta0 is 1.0 in Float64), or neither " *
               "`beta0` nor `gamma0`: the physical-input form, which takes gamma0 from the executing beam's " *
               "reference at compile"
    return _replacement_gamma0(beta0, gamma0)
end

"""
    _removed_ptc_beta0_message(source, beta0, gamma0, remedy) -> String

The refusal of the PTC finite-length cavities' removed `beta0` (alone, or
beside `gamma0`): names the spelling, says it was removed in the hygiene batch
and why, and writes the replacement out (`remedy`). `beta0`/`gamma0` are
`_NOT_GIVEN` where the route does not see the value.
"""
function _removed_ptc_beta0_message(source::AbstractString, beta0, gamma0, remedy::AbstractString)
    value = _given(beta0) ? " (beta0 = $(repr(beta0))" * (_given(gamma0) ? ", gamma0 = $(repr(gamma0)))" : ")") : ""
    spelling = _given(gamma0) ? "the `beta0` plus `gamma0` spelling" * value : "`beta0`" * value
    return "$(source): $(spelling) was $(_REMOVED_IN_HYGIENE_BATCH). The PTC finite-length cavities " *
           "(RFCavitySpec, CrabCavitySpec) take ONE reference input, `gamma0` (finite and above 1), or " *
           "`reference = ReferenceParticle(; charge, mc2, E0 | p0c)`, and derive beta0 = sqrt((gamma0 - 1)" *
           "(gamma0 + 1))/gamma0 from it when compiled, for the wave number k = 2*pi*frequency/(beta0*c), as " *
           "the thin cavities do (owner decision 4): beta0 near the speed of light is an ill-conditioned input " *
           "(about 0.5 % in gamma0 at 275 GeV in Float32). Write " * remedy
end

for k in _PTC_ONE_REFERENCE_KINDS
    _register_removed_stored_key!(k, :beta0,
        "gamma0 = <the reference Lorentz factor, finite and above 1> in place of `beta0`, or the friendly constructor's " *
        "`reference = ReferenceParticle(; charge, mc2, E0 | p0c)`: the PTC finite-length cavities take ONE " *
        "reference input and derive beta0 = sqrt((gamma0 - 1)(gamma0 + 1))/gamma0 from it at compile, as the " *
        "thin cavities do (owner decision 4's rule, applied to these kinds 2026-12-05)";
        stamp=_REMOVED_IN_HYGIENE_BATCH)
end
# The physical-input form takes the compile's reference context (`compile_runtime(spec; reference)`,
# src/knowledge/Knowledge.jl, `_REFERENCE_CONTEXT`): a PTC cavity that stores no `gamma0`.
_takes_reference_context(spec::Union{ElementSpec{:rf_cavity},ElementSpec{:crab_cavity}}) = !hasparam(spec, :gamma0)
# The stored key `reference = ReferenceParticle(...)` stands in for: the class form drops a template's
# `gamma0` when `reference` is given (`_derive_spec`, src/elements/templates.jl; plan step 5b).
_class_form_reference_keys(::Union{Val{:rf_cavity},Val{:crab_cavity}}) = (:gamma0,)

# The value-specific remedy of a stored PTC `beta0` (`_removed_stored_key_message`): the `gamma0` it implies
# (`_ptc_replacement_gamma0`: `beta0 = 1`, the old default, names the beam's gamma0), or the one stored beside it.
for k in _PTC_ONE_REFERENCE_KINDS
    @eval _removed_stored_key_here(::Val{$(QuoteNode(k))}, ::Val{:beta0}, value, siblings) =
        "gamma0 = " * _ptc_replacement_gamma0(value, siblings isa AbstractDict ? get(siblings, :gamma0, _NOT_GIVEN) : _NOT_GIVEN)
end

"""
    _ptc_cavity_reference(source; beta0, gamma0, reference, kwargs...) -> NamedTuple

The friendly constructors' reading of the ONE reference input, run first:
`beta0` refused by name (alone or beside `gamma0`, `nothing` included:
presence is read); `reference = ReferenceParticle(...)` folded to its
`gamma0` (`gamma0` beside it refused by name); neither is the physical-input
form (plan step 5b), the keywords returned without `gamma0`; a numeric
`gamma0` judged now by the compile's derivation
(`_beta_from_gamma`: below 1, at rest, non-finite refused by name), a knob
expression stored and judged where it resolves. Returns the keywords with
`gamma0` in place.
"""
function _ptc_cavity_reference(source::AbstractString; beta0=_NOT_GIVEN, gamma0=_NOT_GIVEN,
                               reference=nothing, kwargs...)
    _given(beta0) && throw(ArgumentError(_removed_ptc_beta0_message(source, beta0, gamma0,
        "$(source)(; ..., gamma0 = $(_ptc_replacement_gamma0(beta0, gamma0))) without `beta0`, or " *
        "$(source)(; ..., reference = ReferenceParticle(; charge, mc2, E0 | p0c))")))
    g = if reference !== nothing
        reference isa ReferenceParticle || throw(ArgumentError(
            "$(source): `reference` must be a ReferenceParticle (ReferenceParticle(; charge, mc2, E0 | p0c)); " *
            "got $(repr(reference))"))
        _given(gamma0) && throw(ArgumentError(
            "$(source): `gamma0` was given beside `reference`; the reference particle fixes gamma0, so drop " *
            "`gamma0` and let `reference` supply it, or drop `reference` and give `gamma0`"))
        reference_gamma(reference)
    else
        # Neither: the physical-input form (the owner's answer 4 of 2026-12-06),
        # no `gamma0` stored, the reference in scope read at compile
        # (`_ptc_cavity_parameters`, `_takes_reference_context`).
        _given(gamma0) || return (; kwargs...)
        gamma0
    end
    (g isa Number || g isa AbstractKnobExpression) || throw(ArgumentError(
        "$(source): `gamma0` must be a number (or a knob expression); got $(repr(g))"))
    g isa AbstractKnobExpression || _beta_from_gamma(g; source=source)
    return (; kwargs..., gamma0=g)
end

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
    # The ONE reference input (owner decision of 2026-12-05): a stored `beta0`
    # (a dictionary mutated past every guarded route) is refused by name at the
    # compile's door (`_REMOVED_STORED_KEYS`); beta0 is derived from `gamma0` in
    # the stored value's precision, refused by name at rest, below it or
    # non-finite (a knob resolving there included), and rounded to `T`.
    _refuse_removed_stored_keys(kind(spec), getfield(spec, :params);
                                source=() -> "the $(_ptc_cavity_constructor(kind(spec))) runtime constructor")
    # The physical-input form (no `gamma0` stored; the owner's answer 4 of
    # 2026-12-06) takes the reference in scope (`_reference_context`: the
    # executing beam's current reference, or compile_runtime's `reference`),
    # the very `gamma0` the friendly constructor's `reference = ref` stores,
    # so the two compile alike bit for bit.
    source = _ptc_cavity_constructor(kind(spec))
    gamma0 = hasparam(spec, :gamma0) ? _declared_param(spec, :gamma0) :
             reference_gamma(_reference_context(source; form="no `gamma0` and no `reference`"))
    beta0 = T(_beta_from_gamma(gamma0; source=source))
    totalpath = getparam(spec, :cavity_totalpath, true)
    # The door's rule (`_check_bool_param`: a flag is a Bool alone, the cavities' rule since they landed and
    # every flag's since plan step 6), run again for a dictionary mutated past the doors.
    _check_bool_param(kind(spec), :cavity_totalpath, totalpath, string(kind(spec)))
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
        bitwise=(:px, :py), turns=3, regime="a zero-length corrector", why="one integrated steering addition in each momentum")
    return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=64,
        turns=3, regime="a distributed corrector",
        why="exact square-root drifts composed with distributed steering; fused products can round differently")
end

function _cross_backend_rounding(op::RFCavity)
    iszero(op.L) && return _rounding_class(untouched=(:x, :px, :y, :py, :z),
        ulp=(:pz,), ulp_bound=8, turns=3, regime="a zero-length PTC cavity", why="one sinusoidal momentum kick and its phase products")
    return _rounding_class(untouched=(:px, :py), ulp=(:x, :y, :z, :pz), ulp_bound=64,
        turns=3, regime="a distributed PTC cavity",
        why="distributed sinusoidal kicks, square-root drifts and accumulated local reference phase")
end

function _cross_backend_rounding(op::CrabCavity)
    iszero(op.L) && return _rounding_class(untouched=(:x, :y, :z),
        ulp=(:px, :py, :pz), ulp_bound=16,
        turns=3, regime="a zero-length PTC crab cavity",
        why="sin/cos RF dipole kick and its coupled longitudinal products")
    return _rounding_class(ulp=_COORDINATE_NAMES, ulp_bound=128,
        turns=3, regime="a distributed PTC crab cavity",
        why="distributed coupled RF dipole kicks, square-root drifts and local reference phase")
end

const _PTC_SPLIT_SCHEMA = (
    L=ParamMeta(type=Real, default=0, unit="m", meaning="nonnegative physical length; the integrated field is uniformly distributed, with a single canonical kick at L=0"),
    nst=ParamMeta(type=Integer, default=1, meaning="positive number of distributed-field integration slices; inactive in the exact L=0 kick limit"),
    integrator_order=ParamMeta(type=Integer, default=2, alternatives=(2, 4), meaning="PTC MODEL=1 splitting order: 2 is symmetric drift-kick-drift; 4 uses PTC's Forest-Ruth coefficients; inactive at L=0"),
    tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
)

const _PTC_CAVITY_SCHEMA = (
    frequency=ParamMeta(type=Real, required=true, unit="Hz", meaning="nonnegative RF frequency; k=2π frequency/(beta0 c), beta0 derived from gamma0, PTC TIME=false with piotr_freq=true"),
    phase=ParamMeta(type=Real, default=0, unit="rad", meaning="additive RF phase at the reference cavity centre; kick argument k*(z+L/2-s)+phase with cavity_totalpath=true, k*z+phase otherwise"),
    gamma0=ParamMeta(type=Union{Nothing,Real}, default=nothing, meaning="reference Lorentz factor, finite and above 1, the ONE reference input: beta0 = sqrt((gamma0-1)(gamma0+1))/gamma0 is derived from it at compile and converts the laboratory RF frequency to the PTC TIME=false wave number k = 2π frequency/(beta0 c); the friendly constructor also takes reference = ReferenceParticle(...) and stores its gamma0. Absent (neither gamma0 nor reference given): the physical-input form, which takes gamma0 at compile from the reference in scope, the executing beam's current reference under execute!(task, beam) or compile_runtime(spec; reference = ReferenceParticle(...)), refused by name without one, beside a ReferenceRamp and downstream of a ThinAcceleratingCavitySpec (plan step 5b). A declared gamma0 is a link of the line's reference chain (it must match the local reference: downstream of an accelerating cavity, beside another cavity's) and, beside a ReferenceRamp, a knob expression reading the ramp's knob (plan step 6). beta0 is no input (removed in the hygiene batch, refused by name on every route). " * _REFERENCE_KEY_NOTHING_RULE),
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
    example = RFCavitySpec(L=0.6, frequency=197.0e6, strength=0.003, phase=0.2, gamma0=3.2, nst=2)
    construction_help = "RFCavitySpec(; L=0, frequency, strength, gamma0, phase=0, cavity_totalpath=true, nst=1, integrator_order=2, tracking_method=Symplectic6DMap(), kwargs...), or with reference=ReferenceParticle(; charge, mc2, E0 | p0c) in place of gamma0, or with neither (the physical-input form: gamma0 taken at compile from the executing beam's current reference, or from compile_runtime(spec; reference = ReferenceParticle(...)), refused by name without one, beside a ReferenceRamp and downstream of a ThinAcceleratingCavitySpec), or RFCavitySpec{T}(; ...). gamma0 is the ONE reference input; beta0 is derived from it at compile and refused by name as an input. No fringe fields, radial Bessel terms, radiation or reference-energy change." * _PTC_ELEMENT_PLACEMENT_HELP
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
                            phase=0.2, gamma0=3.2, nst=2)
    construction_help = "CrabCavitySpec(; L=0, frequency, gamma0, strengthX=0, strengthY=0, phase=0, cavity_totalpath=true, nst=1, integrator_order=2, tracking_method=Symplectic6DMap(), kwargs...), or with reference=ReferenceParticle(; charge, mc2, E0 | p0c) in place of gamma0, or with neither (the physical-input form: gamma0 taken at compile from the executing beam's current reference, or from compile_runtime(spec; reference = ReferenceParticle(...)), refused by name without one, beside a ReferenceRamp and downstream of a ThinAcceleratingCavitySpec), or CrabCavitySpec{T}(; ...). gamma0 is the ONE reference input; beta0 is derived from it at compile and refused by name as an input. Single frequency, no fringe fields, radial Bessel terms, radiation or reference-energy change." * _PTC_ELEMENT_PLACEMENT_HELP
end
