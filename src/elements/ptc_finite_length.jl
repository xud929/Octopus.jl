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
    RFCavitySpec(; frequency, voltage, e0, mc2, charge=1, ...)
    RFCavitySpec(; frequency, voltage, reference=ReferenceParticle(...), ...)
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
owner's decision of 2026-12-05). `reference` also stores its particle, `mc2`
and `charge`, beside `gamma0` (the owner's answer 11 of 2026-12-08), so the
beam check holds the cavity to the executing beam's species as well as its
energy; a flat `gamma0` names an energy and no particle, and is held to the
beam's Lorentz factor only, unless `mc2` (and `charge`, default 1) is
stored beside it: the stored form `reference` writes, accepted as given so a
snapshot or the class form reads back (the owner's answer 9 of 2026-12-08 at plan step 9's interview: documented as the
stored form only; `reference` is the spelling to write). Neither enters the map. Neither given is the PHYSICAL-INPUT form, as
the thin cavities' `voltage` alone is (the owner's answer 4 of 2026-12-06,
plan step 5b): no `gamma0` is stored, and the compile takes it from the
reference in scope, the executing beam's current reference under
`execute!(task, beam)` (a task recompiles the line when the beam's reference
moves) or `compile_runtime(spec; reference = ReferenceParticle(...))`, refused
by name without either; a cavity that stores `gamma0` refuses that keyword.
$(_REFERENCE_KEY_NOTHING_RULE)
Downstream of a `ThinAcceleratingCavitySpec`, a programmed ring supplies the
local reference for physical inputs. A single-pass line requires an explicit
local reference there. The line checks that every declared `gamma0`
matches the local reference. With `TrackingTask(...; reference_program=ref)`,
a declaration must read the program's energy knob. The physical-input form
follows the program directly. `beta0` is no input: given alone, beside
`gamma0`, or stored by any route (the flexible form, an assignment or
placement override, `with_overrides`, a snapshot), it is refused by name with
the `gamma0` that replaces it, before anything is built; a reference at rest
(`gamma0 = 1`), below it, or non-finite is refused by name here (a number) and
at compile (a knob expression, resolved there).

The VOLTAGE route (plan step 7, the owner's answer 12 of 2026-12-07), the thin
ring cavity's: `voltage` in volts with `e0` and `mc2` in eV and `charge`
(default 1), or `reference = ReferenceParticle(...)` (its `E0`, `mc2` and
`charge` stored; a knob-built reference stores its energy expression), or
`voltage` alone (the physical-input form: the reference in scope at compile).
The spec stores these physical inputs and the compile derives `strength =
charge * voltage / (beta0 * e0)` and the pair by the thin cavity's functions,
so at a fixed reference the cavity is the strength route's built from those
numbers bit for bit. A strength key or `gamma0` beside `voltage`, a half
energy, `e0` on the strength route, or the strength route's `mc2`/`charge`
without `gamma0` (or `charge` without `mc2`) is refused by name.
With a `reference_program`, use the voltage route and either give the
program's `reference` or omit it. The host derives the strength and the
wave number at each turn's reference without recompiling the line. An
explicit dimensionless strength must read the program's knob, even if
the strength evaluates to zero. An omitted strength gives the zero kick.

A `TurnValue` can drive the frequency, phase, voltage or strength.
The length, integration settings and phase convention stay fixed.

```julia
RFCavitySpec(; L = 0.6, frequency = 197.0e6, voltage = 2.0e5,
             reference = ReferenceParticle(; charge = 1, mc2 = PMASS_EV, E0 = 3.0e9))
```
"""
abstract type RFCavitySpec{T} end

# `beta0` is declared (and refused first thing, by `_ptc_cavity_reference`) so
# the removed keyword is visible to reflection: the suite's tripwire of the one
# table of removed stored keys derives its rows from the keywords a constructor
# declares and refuses ("Removed stored keys: ...", test/suite/lattice_machine.jl).
function RFCavitySpec(; numeric_type=nothing, beta0=_NOT_GIVEN, kwargs...)
    numeric_type === nothing || return RFCavitySpec{numeric_type}(; beta0=beta0, kwargs...)
    return ElementSpec{:rf_cavity}(_spec_params(; _ptc_cavity_reference("RFCavitySpec", :rf_cavity; beta0=beta0, kwargs...)...))
end
(::Type{RFCavitySpec{T}})(; beta0=_NOT_GIVEN, kwargs...) where {T} =
    ElementSpec{:rf_cavity}(_ptc_typed_params(T, _ptc_cavity_reference("RFCavitySpec{$(T)}", :rf_cavity; beta0=beta0, kwargs...)))

"""
    CrabCavitySpec(; frequency, gamma0, strengthX=nothing, strengthY=nothing, L=0, phase=0,
                    cavity_totalpath=true, nst=1, integrator_order=2,
                    kwargs...)
    CrabCavitySpec(; frequency, reference=ReferenceParticle(...), ...)
    CrabCavitySpec(; frequency, voltageX=0, voltageY=0, e0, mc2, charge=1 | reference, ...)
    CrabCavitySpec{T}(; ...)

A uniformly distributed, single-frequency transverse RF dipole with its
canonical longitudinal kick, in PTC's `TIME=false` model. `strengthX` and
`strengthY` are integrated dimensionless transverse kick amplitudes:
`Δpx = strengthX*sin(θ)`, `Δpy = strengthY*sin(θ)`, and
`Δδ = k*(strengthX*x + strengthY*y)*cos(θ)` for its zero-length limit; a
strength not given (`nothing`, the default) is the zero kick.
These are not `ThinCrabCavitySpec`'s gradient tuples. The voltage route (plan
step 7) gives `voltageX`/`voltageY` (integrated deflecting voltages in volts,
an absent one zero) with the energy as `RFCavitySpec`'s does: `strengthX =
charge * voltageX / (beta0 * e0)` at compile, and the same ramp rule. Frequency, phase, the
ONE reference input `gamma0` (or `reference`; `beta0` derived at compile and
refused by name as an input; its physical-input form, the reference chain and
the `reference_program` checks), `cavity_totalpath`, integration and typed forms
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
    return ElementSpec{:crab_cavity}(_spec_params(; _ptc_cavity_reference("CrabCavitySpec", :crab_cavity; beta0=beta0, kwargs...)...))
end
(::Type{CrabCavitySpec{T}})(; beta0=_NOT_GIVEN, kwargs...) where {T} =
    ElementSpec{:crab_cavity}(_ptc_typed_params(T, _ptc_cavity_reference("CrabCavitySpec{$(T)}", :crab_cavity; beta0=beta0, kwargs...)))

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
_takes_reference_context(spec::Union{ElementSpec{:rf_cavity},ElementSpec{:crab_cavity}}) =
    !hasparam(spec, :gamma0) && !hasparam(spec, :e0)
# The stored key `reference = ReferenceParticle(...)` stands in for: the class form drops a template's
# `gamma0` when `reference` is given (`_derive_spec`, src/elements/templates.jl; plan step 5b).
_class_form_reference_keys(::Union{Val{:rf_cavity},Val{:crab_cavity}}) = (:gamma0, :e0, :mc2, :charge)
# The snapshot keeps the voltage route's inputs at the precision they were given in (`_toml_given_precision_keys`,
# src/lattice/toml.jl), as the typed form stores them (`_ptc_typed_params`; plan step 7).
_toml_given_precision_keys(::Union{Val{:rf_cavity},Val{:crab_cavity}}) = _PTC_VOLTAGE_INPUT_KEYS

# The value-specific remedy of a stored PTC `beta0` (`_removed_stored_key_message`): the `gamma0` it implies
# (`_ptc_replacement_gamma0`: `beta0 = 1`, the old default, names the beam's gamma0), or the one stored beside it.
for k in _PTC_ONE_REFERENCE_KINDS
    @eval _removed_stored_key_here(::Val{$(QuoteNode(k))}, ::Val{:beta0}, value, siblings) =
        "gamma0 = " * _ptc_replacement_gamma0(value, siblings isa AbstractDict ? get(siblings, :gamma0, _NOT_GIVEN) : _NOT_GIVEN)
end

# The PTC cavities' VOLTAGE route (plan step 7, the owner's answer 12 of 2026-12-07): the physical inputs stored
# as the thin ring cavity stores them (`voltage` for `:rf_cavity`, `voltageX`/`voltageY` for `:crab_cavity`, with
# `e0`, `mc2`, `charge`), the dimensionless strengths and the reference pair derived at compile by the thin
# cavity's functions (`_reference_pair_fold`, `_rf_strength_fold`), so a reference program moves the
# strength with the energy.
"The strength keys of a PTC cavity kind: `(:strength,)` for `:rf_cavity`, `(:strengthX, :strengthY)` for `:crab_cavity`."
_ptc_strength_keys(k::Symbol) = k === :rf_cavity ? (:strength,) : (:strengthX, :strengthY)
"The voltage keys of a PTC cavity kind, one per strength key: `(:voltage,)` or `(:voltageX, :voltageY)`."
_ptc_voltage_keys(k::Symbol) = k === :rf_cavity ? (:voltage,) : (:voltageX, :voltageY)
# The keys the typed form keeps at the precision they were given in (the thin cavities' rule,
# `_typed_cavity_params`): the compile derives the strengths and the pair from them in THAT precision.
const _PTC_VOLTAGE_INPUT_KEYS = (:voltage, :voltageX, :voltageY, :e0, :mc2, :charge)
"Whether a PTC cavity spec is on the voltage route (it stores a voltage key)."
_ptc_voltage_route(spec) = any(key -> hasparam(spec, key), _ptc_voltage_keys(kind(spec)))

"""
    _ptc_cavity_reference(source, kind; beta0, gamma0, reference, e0, mc2, charge, kwargs...) -> NamedTuple

The friendly constructors' reading of the ONE reference input, run first:
`beta0` refused by name (alone or beside `gamma0`, `nothing` included:
presence is read). The STRENGTH route (no voltage key): `reference =
ReferenceParticle(...)` folded to its `gamma0` (`gamma0` beside it refused by
name); neither is the physical-input form (plan step 5b), the keywords
returned without `gamma0`; a numeric `gamma0` judged now by the compile's
derivation (`_beta_from_gamma`: below 1, at rest, non-finite refused by name),
a knob expression stored and judged where it resolves; `e0` refused by name
(read on the voltage route only); the particle, `mc2` and `charge` (default 1),
stored beside `gamma0` when given flat with it or taken from `reference` (the
owner's answer 11 of 2026-12-08; without `gamma0`, or `charge` without `mc2`,
refused by name, `_check_voltage_route_keywords`). The VOLTAGE route (plan step
7, a voltage key given: `voltage` for `RFCavitySpec`, `voltageX`/`voltageY` for
`CrabCavitySpec`, the other kind's key refused by name): a strength key or
`gamma0` beside it refused by name (two spellings of one kick, or of one
reference); `reference = ref` stores `e0 = ref.E0` (a knob-built reference's
expression), `mc2` and `charge`, a flat reference keyword beside it refused;
flat `e0` and `mc2` (and `charge`, default 1) stored as given, one without the
other refused; none of them is the physical-input voltage form, the reference
in scope read at compile (`charge` alone refused, as the thin cavity refuses
it); a numeric pair judged now (`_reference_pair_fold`). Returns the keywords to
store.
"""
function _ptc_cavity_reference(source::AbstractString, k::Symbol; beta0=_NOT_GIVEN, gamma0=_NOT_GIVEN,
                               reference=nothing, e0=_NOT_GIVEN, mc2=_NOT_GIVEN, charge=_NOT_GIVEN, kwargs...)
    _given(beta0) && throw(ArgumentError(_removed_ptc_beta0_message(source, beta0, gamma0,
        "$(source)(; ..., gamma0 = $(_ptc_replacement_gamma0(beta0, gamma0))) without `beta0`, or " *
        "$(source)(; ..., reference = ReferenceParticle(; charge, mc2, E0 | p0c))")))
    vkeys = _ptc_voltage_keys(k); skeys = _ptc_strength_keys(k)
    for key in (:voltage, :voltageX, :voltageY)
        (haskey(kwargs, key) && !(key in vkeys)) && throw(ArgumentError(
            "$(source): `$(key)` is not this cavity's voltage key; its voltage route takes " *
            join(("`$v`" for v in vkeys), " and ") * " (with e0, mc2, charge or reference = ReferenceParticle(...))"))
    end
    any(key -> haskey(kwargs, key), vkeys) &&
        return _ptc_voltage_reference(source, vkeys, skeys; gamma0, reference, e0, mc2, charge, kwargs...)
    # `e0` is refused on the strength route whatever else is given (its energy is gamma0), before the reference
    # is read, as before the particle was stored
    _given(e0) && _check_voltage_route_keywords(source; e0, mc2, charge, gamma0)
    g, particle = if reference !== nothing
        reference isa ReferenceParticle || throw(ArgumentError(
            "$(source): `reference` must be a ReferenceParticle (ReferenceParticle(; charge, mc2, E0 | p0c)); " *
            "got $(repr(reference))"))
        for (name, value) in ((:gamma0, gamma0), (:mc2, mc2), (:charge, charge))
            _given(value) && throw(ArgumentError(
                "$(source): `$(name)` was given beside `reference`; the reference particle fixes gamma0, mc2 and " *
                "charge, so drop `$(name)` and let `reference` supply it, or drop `reference` and give the flat " *
                "keywords"))
        end
        # the reference's gamma0 and, since the owner's answer 11 of 2026-12-08, its particle, stored beside
        # gamma0 so the beam check's species half reaches the cavity
        reference_gamma(reference), (; mc2=reference.mc2, charge=reference.charge)
    else
        # the flat particle beside gamma0 (`mc2`, `charge`; refused without gamma0, `charge` without `mc2`)
        _check_voltage_route_keywords(source; e0, mc2, charge, gamma0)
        # Neither: the physical-input form (the owner's answer 4 of 2026-12-06),
        # no `gamma0` stored, the reference in scope read at compile
        # (`_ptc_cavity_parameters`, `_takes_reference_context`).
        _given(gamma0) || return (; kwargs...)
        gamma0, _strength_route_particle(_given(mc2) ? mc2 : nothing, _given(charge) ? charge : 1)
    end
    (g isa Number || g isa AbstractKnobExpression) || throw(ArgumentError(
        "$(source): `gamma0` must be a number (or a knob expression); got $(repr(g))"))
    g isa AbstractKnobExpression || _beta_from_gamma(g; source=source)
    # stored by the one rule the thin cavities read (`_stored_reference_input`, plan step 8, FX-CV2, R1b-4)
    return (; kwargs..., gamma0=_stored_reference_input(Float64, g), particle...)
end

"The voltage route of [`_ptc_cavity_reference`](@ref) (plan step 7): the keywords to store, refusals by name."
function _ptc_voltage_reference(source::AbstractString, vkeys, skeys; gamma0, reference, e0, mc2, charge, kwargs...)
    vtext = join(("`$v`" for v in vkeys), "/"); stext = join(("`$s`" for s in skeys), "/")
    any(key -> haskey(kwargs, key), skeys) && throw(ArgumentError(
        "$(source): give either $(vtext) (the voltage route, with e0, mc2, charge or reference = " *
        "ReferenceParticle(...)) or $(stext) (the strength route, with gamma0), not both: two spellings of one kick"))
    _given(gamma0) && throw(ArgumentError(
        "$(source): `gamma0` was given beside $(vtext); the voltage route derives gamma0 (and beta0) from its " *
        "energy, e0 and mc2 or reference = ReferenceParticle(...), so drop `gamma0`, or give the strength route " *
        "($(stext) with gamma0)"))
    for key in vkeys
        haskey(kwargs, key) || continue
        v = kwargs[key]
        ((v isa Real && !(v isa Bool)) || v isa AbstractKnobExpression) || throw(ArgumentError(
            "$(source): `$(key)` must be a real number in volts (or a knob expression); got $(repr(v))"))
    end
    if reference !== nothing
        reference isa ReferenceParticle || throw(ArgumentError(
            "$(source): `reference` must be a ReferenceParticle (ReferenceParticle(; charge, mc2, E0 | p0c)); " *
            "got $(repr(reference))"))
        for (name, value) in ((:e0, e0), (:mc2, mc2), (:charge, charge))
            _given(value) && throw(ArgumentError(
                "$(source): `$(name)` was given beside `reference`; the reference particle fixes e0, mc2 and " *
                "charge, so drop `$(name)` and let `reference` supply it, or drop `reference` and give the flat keywords"))
        end
        e0v, mc2v, qv = reference.E0, reference.mc2, reference.charge
    elseif !_given(e0) && !_given(mc2)
        _given(charge) && throw(ArgumentError(
            "$(source): `charge` was given with $(vtext) but without `e0` and `mc2`. The physical-input form is " *
            "the voltage alone: it takes charge, e0 and mc2 from the executing beam's reference (or from " *
            "compile_runtime(spec; reference = ReferenceParticle(...))). Give `e0` and `mc2` with `charge`, or " *
            "reference = ReferenceParticle(; charge, mc2, E0 | p0c), or drop `charge`"))
        return (; kwargs...)
    else
        (_given(e0) && _given(mc2)) || throw(ArgumentError(
            "$(source) with $(vtext) needs both `e0` and `mc2` (the reference energy and rest energy in eV), so " *
            "the strength and the reference pair can be derived; or give reference = ReferenceParticle(...), or " *
            "neither (the physical-input form)"))
        for (name, value) in ((:e0, e0), (:mc2, mc2), (:charge, charge))
            _given(value) && !(value isa Number || value isa AbstractKnobExpression) && throw(ArgumentError(
                "$(source): `$(name)` must be a number (or a knob expression); got $(repr(value))"))
        end
        e0v, mc2v, qv = e0, mc2, (_given(charge) ? charge : 1)
    end
    _reference_pair_fold(e0v, mc2v; source=source)       # the eager checks on numbers (gamma0 >= 1)
    return (; kwargs..., e0=e0v, mc2=mc2v, charge=qv)
end

"""
    _ptc_typed_params(T, params::NamedTuple) -> Dict{Symbol,Any}

`_typed_spec_params(T; params...)` with the voltage route's physical inputs (`_PTC_VOLTAGE_INPUT_KEYS`) left at
the precision they were given in, the thin cavities' rule (`_typed_cavity_params`): the compile derives the
strengths and the pair from them in that precision and rounds to `T`. The strength route's `gamma0` is narrowed
to `T` as before plan step 7 (its compiled cavity unchanged bit for bit).
"""
function _ptc_typed_params(::Type{T}, p::NamedTuple) where {T}
    rest = (; (k => v for (k, v) in pairs(p) if !(k in _PTC_VOLTAGE_INPUT_KEYS))...)
    d = _typed_spec_params(T; rest...)
    for k in _PTC_VOLTAGE_INPUT_KEYS
        haskey(p, k) && (d[k] = p[k])
    end
    # The typed strength route rounds gamma0 before its square root.
    # A raw spec and a placement override both bypass this conversion.
    if haskey(p, :gamma0) && p.gamma0 isa AbstractKnobExpression && _has_turn_value(p.gamma0)
        d[:_turn_inputs] = (; gamma0=p.gamma0)
    end
    return d
end

function _ptc_turn_narrows_gamma(spec)
    inputs = getparam(spec, :_turn_inputs)
    return inputs !== nothing && haskey(inputs, :gamma0) &&
           !(:gamma0 in getparam(spec, :_turn_overrides, ())) &&
           inputs.gamma0 === getparam(spec, :gamma0)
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
    return _ptc_finite_value(kind(spec),key,T(getparam(spec, key, default)))
end
function _ptc_finite_value(kind, key, value)
    isfinite(value) || throw(ArgumentError("$(kind): $(key) must be finite"))
    return value
end

function _ptc_frequency(kind, frequency)
    isfinite(frequency) && real(frequency) >= 0 || throw(ArgumentError(
        "$(kind): frequency must be finite and nonnegative"))
    return frequency
end
_ptc_wave_number(frequency::T, beta0::T) where {T} = T(2) * T(pi) * frequency / (T(CLIGHT) * beta0)

function _ptc_cavity_parameters(spec, ::Type{T}) where {T}
    L, nst, order = _ptc_split_parameters(spec, T)
    frequency = _ptc_frequency(kind(spec), T(param(spec, :frequency)))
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
    pair = _ptc_reference_pair(spec, source)
    beta0 = T(pair.beta0)
    totalpath = getparam(spec, :cavity_totalpath, true)
    # The door's rule (`_check_bool_param`: a flag is a Bool alone, the cavities' rule since they landed and
    # every flag's since plan step 6), run again for a dictionary mutated past the doors.
    _check_bool_param(kind(spec), :cavity_totalpath, totalpath, string(kind(spec)))
    k = _ptc_wave_number(frequency, beta0)
    return L, frequency, phase, beta0, k, totalpath, nst, order, pair
end

"""
    _ptc_reference_pair(spec, source) -> (; beta0, gamma0, e0, charge, voltage_route)

The reference a PTC cavity compiles against, unrounded (the caller rounds `beta0` to `T`). The strength route:
the stored `gamma0`, or the physical-input form's reference in scope (`_reference_context`, refused by name
without one), `beta0 = _beta_from_gamma(gamma0)` (bit for bit the compile before plan step 7). The voltage route
(plan step 7): the stored `e0`, `mc2`, `charge`, or the reference in scope's for the physical-input voltage form,
through `_reference_pair_fold`, the thin ring cavity's derivation; a stored strength key or `gamma0` beside a
voltage key, or a stored `e0` on the strength route (or its particle without `gamma0`), refused by name
(`_ptc_stray_reference_message`, the rule of every override route). `e0` and `charge` are `nothing` on the
strength route.
"""
function _ptc_reference_pair(spec, source::AbstractString)
    stray = _ptc_stray_reference_message(source, kind(spec), key -> hasparam(spec, key))
    stray === nothing || throw(ArgumentError(stray))
    if _ptc_voltage_route(spec)
        if hasparam(spec, :e0)
            e0 = param(spec, :e0); mc2 = _declared_param(spec, :mc2); charge = getparam(spec, :charge, 1)
        else
            ref = _reference_context(source; form="a voltage without `e0` and `reference`")
            e0, mc2, charge = ref.E0, ref.mc2, ref.charge
        end
        beta0, gamma0 = _reference_pair_fold(e0, mc2; source=source)
        return (beta0=beta0, gamma0=gamma0, e0=e0, charge=charge, voltage_route=true)
    end
    gamma0 = hasparam(spec, :gamma0) ? _declared_param(spec, :gamma0) :
             reference_gamma(_reference_context(source; form="no `gamma0` and no `reference`"))
    return (beta0=_beta_from_gamma(gamma0; source=source), gamma0=gamma0, e0=nothing, charge=nothing, voltage_route=false)
end

"""
    _ptc_strength(spec, key, pair, T) -> T

A PTC cavity's dimensionless strength `key` (`:strength`, `:strengthX`, `:strengthY`) as the compile reads it: the
stored value on the strength route (0 when not given: absent or `nothing`, the declared default), and on the voltage route (plan step 7)
`charge * V / (beta0 * e0)` of the matching voltage key (`_rf_strength_fold`, the thin ring cavity's arithmetic, on
the unrounded `beta0` of `pair`; 0 when that voltage is absent), rounded to `T` and refused by name when not finite.
"""
function _ptc_strength(spec, key::Symbol, pair, ::Type{T}) where {T}
    input = pair.voltage_route ?
        _ptc_voltage_keys(kind(spec))[findfirst(==(key), _ptc_strength_keys(kind(spec)))] : key
    value = getparam(spec, input)
    pair.voltage_route && hasparam(spec, input) && value === nothing &&
        throw(ArgumentError("$(kind(spec)): $(input) must be a number"))
    return _ptc_strength_number(value, pair, T, kind(spec), key)
end

function _ptc_strength_number(given, pair, ::Type{T}, kind, key) where {T}
    value = given === nothing ? zero(T) :
            pair.voltage_route ? T(_rf_strength_fold(given, pair.e0, pair.charge, pair.beta0)) : T(given)
    isfinite(value) || throw(ArgumentError("$(kind): $(key) must be finite" *
                                           (pair.voltage_route ? " (derived from its voltage)" : "")))
    return value
end

"""
    _ptc_stray_reference_message(source, kind, has) -> Union{Nothing,String}

The PTC cavities' rule for a key the stored route never reads (plan step 7; the thin cavities'
`_rf_stray_reference_message` with the PTC keys), ONE function for the compile (`_ptc_reference_pair`) and the
door of every override route (`_stray_override_message`): a voltage key beside a strength key (two spellings of
one kick); `gamma0` beside a voltage key (the voltage route derives it); `mc2` or `charge` beside a voltage key
without `e0` (the physical-input form takes them from the reference in scope); `e0` on the strength route (read
on the voltage route only), and the strength route's particle without `gamma0` or `charge` without `mc2`
(`_strength_route_particle_message`, the owner's answer 11 of 2026-12-08). `nothing` when none applies.
"""
function _ptc_stray_reference_message(source::AbstractString, k::Symbol, has)
    vkeys = _ptc_voltage_keys(k); skeys = _ptc_strength_keys(k)
    vtext = join(("`$v`" for v in vkeys), "/"); stext = join(("`$s`" for s in skeys), "/")
    if any(has, vkeys)
        any(has, skeys) && return "$(source): the element stores both $(vtext) and $(stext), two spellings of one " *
            "kick; the compile takes neither silently. Store the voltage route ($(vtext), e0, mc2, charge) or the " *
            "strength route ($(stext), gamma0), not both"
        has(:gamma0) && return "$(source): the element stores both $(vtext) and `gamma0`; the voltage route derives " *
            "gamma0 (and beta0) from its energy, `e0`/`mc2` or the reference in scope, so the stored gamma0 would be " *
            "read by nothing. Store the voltage route ($(vtext), e0, mc2, charge) or the strength route ($(stext), " *
            "gamma0), not both"
        has(:e0) && return (has(:mc2) ? nothing : "$(source): the element stores $(vtext) and `e0` without `mc2`; " *
            "the voltage route derives the reference pair from both. Store `mc2` beside `e0`, or drop `e0` (the " *
            "physical-input form)")
        stray = [key for key in (:mc2, :charge) if has(key)]
        isempty(stray) && return nothing
        return "$(source): the element stores $(vtext) and " * join(("`$key`" for key in stray), " and ") *
               " without `e0`: the physical-input form (the voltage alone) takes e0, mc2 and charge from the " *
               "reference in scope, so the stored value would be read by nothing. Store e0 and mc2 beside them " *
               "(the voltage route), or drop them"
    end
    has(:e0) && return "$(source): the element stores " *
           join(("`$key`" for key in (:e0, :mc2, :charge) if has(key)), ", ") * " without a voltage " *
           "($(vtext)); e0 is read on the voltage route only, the strength route's energy being gamma0, so on the " *
           "strength route it would be read by nothing. Store the strength route ($(stext), gamma0, and the " *
           "particle's mc2 and charge) or the voltage route ($(vtext), e0, mc2, charge), not a mix"
    # the strength route's particle beside gamma0 (the owner's answer 11 of 2026-12-08), the thin cavities' rule
    return _strength_route_particle_message(source, has, stext)
end
_stray_override_message(spec::Union{ElementSpec{:rf_cavity},ElementSpec{:crab_cavity}}, has) =
    _ptc_stray_reference_message("ElementSpec{:$(kind(spec))}", kind(spec), has)

function Corrector(spec::ElementSpec{:corrector},
                   method::AbstractTrackingMethod=tracking_method(spec))
    T = numeric_type(spec)
    L, nst, order = _ptc_split_parameters(spec, T)
    return Corrector(method, L, _ptc_finite_parameter(spec, :hkick, T),
                     _ptc_finite_parameter(spec, :vkick, T), nst, order)
end

struct _TurnCorrector{F}
    kicks::F
end
function _turn_realiser(row, spec::ElementSpec{:corrector}, base::Corrector,
                        reference_program, circumference)
    return _TurnCorrector(_turn_fields!(row, (_declared_param(spec,:hkick), _declared_param(spec,:vkick))))
end
function (f::_TurnCorrector)(op::Corrector{M,T}, ref) where {M,T}
    return Corrector(op.method, op.L,
        _ptc_finite_value(:corrector,:hkick,T(_turn_read(f.kicks[1]))),
        _ptc_finite_value(:corrector,:vkick,T(_turn_read(f.kicks[2]))),
        op.nst, op.integrator_order)
end

function RFCavity(spec::ElementSpec{:rf_cavity},
                  method::AbstractTrackingMethod=tracking_method(spec))
    T = numeric_type(spec)
    L, frequency, phase, beta0, k, totalpath, nst, order, pair = _ptc_cavity_parameters(spec, T)
    (pair.voltage_route || hasparam(spec, :strength)) || throw(ArgumentError(
        "RFCavitySpec: the element stores neither `strength` (the strength route, with gamma0) nor `voltage` (the " *
        "voltage route, with e0, mc2, charge, or alone for the physical-input form)"))
    strength = _ptc_strength(spec, :strength, pair, T)
    return RFCavity(method, L, frequency, strength, phase, beta0,
                    k, totalpath, nst, order)
end

function CrabCavity(spec::ElementSpec{:crab_cavity},
                    method::AbstractTrackingMethod=tracking_method(spec))
    T = numeric_type(spec)
    L, frequency, phase, beta0, k, totalpath, nst, order, pair = _ptc_cavity_parameters(spec, T)
    return CrabCavity(method, L, frequency, _ptc_strength(spec, :strengthX, pair, T),
                      _ptc_strength(spec, :strengthY, pair, T), phase, beta0,
                      k, totalpath, nst, order)
end

# Apply the same pre-derivation conversion at the nominal value. This
# compile-time correction also covers a contextless track of the base.
function _turn_base(spec::Union{ElementSpec{:rf_cavity},ElementSpec{:crab_cavity}}, base)
    _ptc_turn_narrows_gamma(spec) || return base
    nominal = _turn_nominal(spec)
    params(nominal)[:gamma0] = typeof(base.beta0)(param(nominal, :gamma0))
    return runtime_type(nominal, base.method)(nominal, base.method)
end

# Fixed integration settings and length stay on the bound element. Bind
# just the physical inputs. An absent plane stays at the exact zero of
# the compiler even when the other plane uses the voltage route.
struct _TurnPTCCavity{R,F,P,A,V}
    reference::R
    frequency::F
    phase::P
    amplitudes::A
    voltage::Val{V}
end

function _turn_realiser(row, spec::Union{ElementSpec{:rf_cavity},ElementSpec{:crab_cavity}},
                        base, reference_program, circumference)
    voltage = _ptc_voltage_route(spec)
    keys = voltage ? _ptc_voltage_keys(kind(spec)) : _ptc_strength_keys(kind(spec))
    amplitudes = map(key -> _turn_field!(row, getparam(spec, key)), keys)
    reference = _turn_cavity_reference!(row, spec, typeof(base.beta0);
                                        typed_gamma=_ptc_turn_narrows_gamma(spec))
    return _TurnPTCCavity(reference, _turn_field!(row, param(spec, :frequency)),
                          _turn_field!(row, _declared_param(spec, :phase)),
                          amplitudes, Val(voltage))
end

@inline function (f::_TurnPTCCavity{R,F,P,A,V})(base, ref) where {R,F,P,A,V}
    T = typeof(base.beta0)
    kind = base isa RFCavity ? :rf_cavity : :crab_cavity
    pair = _turn_cavity_pair(f.reference, ref, T, _ptc_cavity_constructor(kind), V)
    b = T(pair.beta0)
    frequency = _ptc_frequency(kind, T(_turn_read(f.frequency)))
    phase = _finite_turn_cavity_value(T(_turn_read(f.phase)), :phase)
    k = _ptc_wave_number(frequency, b)
    if base isa RFCavity
        s = _ptc_strength_number(_turn_read(f.amplitudes[1]), pair, T, kind, :strength)
        return RFCavity(base.method, base.L, frequency, s, phase, b, k,
                        base.cavity_totalpath, base.nst, base.integrator_order)
    end
    sx = _ptc_strength_number(_turn_read(f.amplitudes[1]), pair, T, kind, :strengthX)
    sy = _ptc_strength_number(_turn_read(f.amplitudes[2]), pair, T, kind, :strengthY)
    return CrabCavity(base.method, base.L, frequency, sx, sy, phase, b, k,
                      base.cavity_totalpath, base.nst, base.integrator_order)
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
        c1, c2, c3, c4 = _forest_ruth_coefficients(T)
        d1 = ds * c1; d2 = ds * c2
        f1 = fraction * c3; f2 = fraction * c4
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

const _PTC_SPLIT_SCHEMA = (
    L=ParamMeta(type=Real, default=0, unit="m", meaning="nonnegative physical length; the integrated field is uniformly distributed, with a single canonical kick at L=0"),
    nst=ParamMeta(type=Integer, default=1, meaning="positive number of distributed-field integration slices; inactive in the exact L=0 kick limit"),
    integrator_order=ParamMeta(type=Integer, default=2, alternatives=(2, 4), meaning="PTC MODEL=1 splitting order: 2 is symmetric drift-kick-drift; 4 uses PTC's Forest-Ruth coefficients; inactive at L=0"),
    tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
)

const _PTC_CAVITY_SCHEMA = (
    frequency=ParamMeta(type=Real, required=true, unit="Hz", meaning="nonnegative RF frequency; k=2π frequency/(beta0 c), beta0 derived from gamma0, PTC TIME=false with piotr_freq=true"),
    phase=ParamMeta(type=Real, default=0, unit="rad", meaning="additive RF phase at the reference cavity centre; kick argument k*(z+L/2-s)+phase with cavity_totalpath=true, k*z+phase otherwise"),
    gamma0=ParamMeta(type=Union{Nothing,Real}, default=nothing, meaning="reference Lorentz factor, finite and above 1, the ONE reference input: beta0 = sqrt((gamma0-1)(gamma0+1))/gamma0 is derived from it at compile and converts the laboratory RF frequency to the PTC TIME=false wave number k = 2π frequency/(beta0 c); the friendly constructor also takes reference = ReferenceParticle(...) and stores its gamma0 with its particle, mc2 and charge, beside it (the owner's answer 11 of 2026-12-08: the beam check then holds the cavity to the executing beam's species; a bare gamma0 names an energy and no particle, held to the beam's Lorentz factor only). Absent (neither gamma0 nor reference given): the physical-input form, which takes gamma0 at compile from the reference in scope, the executing beam's current reference under execute!(task, beam) or compile_runtime(spec; reference = ReferenceParticle(...)), refused by name without one and downstream of a ThinAcceleratingCavitySpec on a single-pass line. A programmed ring supplies the local reference (plan step 5b). A declared gamma0 is a link of the line's reference chain (it must match the local reference: downstream of an accelerating cavity, beside another cavity's) and must follow the reference_program knob when one is active. beta0 is no input (removed in the hygiene batch, refused by name on every route). " * _REFERENCE_KEY_NOTHING_RULE),
    cavity_totalpath=ParamMeta(type=Bool, default=true, meaning="advance the RF phase with the actual local reference path through the finite cavity, centred at L/2; false models PTC no_cavity_totalpath=1; inactive at L=0 or when method 2 with nst=1 samples only the centre"),
    e0=ParamMeta(type=Union{Nothing,Real}, default=nothing, unit="eV", meaning="the VOLTAGE route's reference TOTAL energy in eV (plan step 7; reference = ReferenceParticle(...) stores its E0 here, a knob-built reference its expression, so it follows the reference_program knob at every turn), stored as given; with mc2 it gives the pair (gamma0, beta0) and the strength charge*V/(beta0*e0) at compile, by the thin ring cavity's functions; absent on the strength route and on the physical-input form. " * _REFERENCE_KEY_NOTHING_RULE),
    mc2=ParamMeta(type=Union{Nothing,Real}, default=nothing, unit="eV", meaning="the reference particle's rest energy in eV (PMASS_EV, EMASS_EV, or the reference's mc2), stored as given: on the voltage route an input of the derived strengths and pair; on the strength route, beside gamma0, the particle gamma0 names (reference = ReferenceParticle(...) stores it; given directly beside gamma0 it is read as that stored form, the form a snapshot or the class form hands back, documented as the stored form only; the owner's answers 11 and 9 of 2026-12-08), read by no number of the map and by the beam check, which holds the cavity to the executing beam's species; absent on a strength route given a bare gamma0 (no species check: an energy names no particle) and on the physical-input forms. " * _REFERENCE_KEY_NOTHING_RULE),
    charge=ParamMeta(type=Union{Nothing,Real}, default=nothing, meaning="the reference particle's charge in units of the elementary charge, signed, stored as given (1 when the flat keywords leave it out; the reference's charge with reference = ...): on the voltage route an input of the derived strengths; on the strength route, with mc2 beside gamma0, the particle's charge, read by the beam check's species half only (the owner's answer 11 of 2026-12-08; refused without mc2); absent on a strength route given a bare gamma0, and on the physical-input forms, which take it from the reference in scope. " * _REFERENCE_KEY_NOTHING_RULE),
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
    # Registry example at a typical beam (plan step 8, the owner's answer 14 of 2026-12-08; 275 GeV protons, the GPU
    # survey's fixed point; values and sources in that batch's record): an orbit corrector's tens of
    # microradians (2 and 1 mrad until then: 20 mm at beta 10 m, beyond any aperture), 0.5 mm at beta 10 m.
    example = CorrectorSpec(L=0.3, hkick=5.0e-5, vkick=-2.5e-5, nst=2)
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
        strength=ParamMeta(type=Union{Nothing,Real}, default=nothing, meaning="integrated dimensionless canonical momentum kick per unit sin, the STRENGTH route (with gamma0); source voltage, charge and phase conventions must be converted explicitly. The VOLTAGE route stores voltage (with e0, mc2, charge) instead and derives strength = charge*voltage/(beta0*e0) at compile (plan step 7). With reference_program an explicit strength must read the program's energy knob, even for zero. Use voltage for a fixed physical field."),
        voltage=ParamMeta(type=Union{Nothing,Real}, default=nothing, unit="V", meaning="peak integrated voltage in volts, the VOLTAGE route's physical input (plan step 7), stored as given with e0, mc2 and charge (or reference = ReferenceParticle(...)), from which the compile derives strength = charge*voltage/(beta0*e0) and the pair, bit for bit the strength route's element built from those numbers; alone, the physical-input form (the reference in scope). With reference_program the strength follows the energy at each turn."),
        _PTC_CAVITY_SCHEMA...,
        _PTC_SPLIT_SCHEMA...,
        _PLACEMENT_PARAMS...,
    )
    # Registry example at a typical beam (plan step 8, the owner's answer 14 of 2026-12-08; 275 GeV protons, the GPU
    # survey's fixed point; values and sources in that batch's record): the typical beam's gamma0
    # (3.2 until then) and 12 MV (the thin ring cavity's example) normalized to it, strength = 12 MV / 275 GV (0.003,
    # 825 MV at this energy, until then).
    example = RFCavitySpec(L=0.6, frequency=197.0e6, strength=12.0e6 / 275.0e9, phase=0.2, gamma0=275.0e9 / PMASS_EV, nst=2)
    construction_help = "RFCavitySpec(; L=0, frequency, strength, gamma0, phase=0, cavity_totalpath=true, nst=1, integrator_order=2, tracking_method=Symplectic6DMap(), kwargs...) (the strength route), or RFCavitySpec(; frequency, voltage, e0, mc2, charge=1, ...) or RFCavitySpec(; frequency, voltage, reference=ReferenceParticle(...), ...) (the voltage route, plan step 7: strength = charge*voltage/(beta0*e0) and the pair derived at compile, so with reference_program the strength follows the energy at each turn; voltage alone is its physical-input form; a plain strength given with reference_program, zero included, is refused by name with this remedy), or with reference=ReferenceParticle(; charge, mc2, E0 | p0c) in place of gamma0 (its gamma0 stored with its particle, mc2 and charge, which the beam check holds to the executing beam's species; stored as mc2 and charge beside gamma0, the form a snapshot or the class form reads back, documented as the stored form only; the owner's answers 11 and 9 of 2026-12-08), or with neither (the physical-input form: gamma0 taken at compile from the executing beam's current reference, or from compile_runtime(spec; reference = ReferenceParticle(...)), refused by name without one and downstream of a ThinAcceleratingCavitySpec on a single-pass line. A programmed ring supplies the local reference), or RFCavitySpec{T}(; ...). gamma0 is the ONE reference input; beta0 is derived from it at compile and refused by name as an input. TurnValue may drive frequency, phase, voltage or strength. Length and integration settings stay fixed. No fringe fields, radial Bessel terms, radiation or reference-energy change." * _PTC_ELEMENT_PLACEMENT_HELP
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
        strengthX=ParamMeta(type=Union{Nothing,Real}, default=nothing, meaning="integrated dimensionless horizontal sinusoidal kick amplitude Δpx=strengthX sinθ, the STRENGTH route (with gamma0); differs from ThinCrabCavitySpec's gradient tuple. Not given (the default, nothing) is the zero kick. The voltage route derives it from voltageX at compile (plan step 7); with reference_program an explicit strengthX must read the program's energy knob, even for zero. Use voltageX for a fixed physical field."),
        strengthY=ParamMeta(type=Union{Nothing,Real}, default=nothing, meaning="integrated dimensionless vertical sinusoidal kick amplitude Δpy=strengthY sinθ; longitudinal kick is k*(strengthX*x+strengthY*y) cosθ. Not given (the default, nothing) is the zero kick. The voltage route derives it from voltageY at compile (plan step 7); with reference_program the same rule applies as for strengthX."),
        voltageX=ParamMeta(type=Union{Nothing,Real}, default=nothing, unit="V", meaning="integrated horizontal deflecting voltage in volts, the VOLTAGE route's physical input (plan step 7), stored as given with e0, mc2 and charge (or reference = ReferenceParticle(...)): strengthX = charge*voltageX/(beta0*e0) at compile (0 when only voltageY is given); alone with voltageY, the physical-input form."),
        voltageY=ParamMeta(type=Union{Nothing,Real}, default=nothing, unit="V", meaning="integrated vertical deflecting voltage in volts, the voltage route's physical input (plan step 7): strengthY = charge*voltageY/(beta0*e0) at compile (0 when only voltageX is given)."),
        _PTC_CAVITY_SCHEMA...,
        _PTC_SPLIT_SCHEMA...,
        _PLACEMENT_PARAMS...,
    )
    # Registry example at a typical beam (plan step 8, the owner's answer 14 of 2026-12-08; 275 GeV protons, the GPU
    # survey's fixed point; values and sources in that batch's record): an EIC hadron crab
    # cavity on the typical beam's gamma0: 197 MHz at the crabbing (zero-crossing) phase, strengthX = tan(theta_c) /
    # (k sqrt(beta* beta_cc)) = 0.0125 / (4.129 m^-1 sqrt(0.8 m x 1300 m)) = 9.39e-5 (validation/eic_emittance_benchmark.jl's
    # 275 GeV proton beta* and crab beta, the 12.5 mrad half crossing angle), horizontal only (strengthY not given);
    # strengthX 2e-3, strengthY -1e-3, phase 0.2 and gamma0 3.2 until then.
    example = CrabCavitySpec(L=0.6, frequency=197.0e6, strengthX=9.39e-5, phase=0.0, gamma0=275.0e9 / PMASS_EV, nst=2)
    construction_help = "CrabCavitySpec(; L=0, frequency, gamma0, strengthX=nothing, strengthY=nothing, phase=0, cavity_totalpath=true, nst=1, integrator_order=2, tracking_method=Symplectic6DMap(), kwargs...) (the strength route), or CrabCavitySpec(; frequency, voltageX, voltageY, e0, mc2, charge=1, ...) or with reference=ReferenceParticle(...) beside voltageX/voltageY (the voltage route, plan step 7: strengthX = charge*voltageX/(beta0*e0), strengthY likewise, and the pair derived at compile; the voltages alone are its physical-input form; a plain strengthX/strengthY given with reference_program, zero included, is refused by name with this remedy; not given, nothing, is the zero kick), or with reference=ReferenceParticle(; charge, mc2, E0 | p0c) in place of gamma0 (its gamma0 stored with its particle, mc2 and charge, which the beam check holds to the executing beam's species; stored as mc2 and charge beside gamma0, the form a snapshot or the class form reads back, documented as the stored form only; the owner's answers 11 and 9 of 2026-12-08), or with neither (the physical-input form: gamma0 taken at compile from the executing beam's current reference, or from compile_runtime(spec; reference = ReferenceParticle(...)), refused by name without one and downstream of a ThinAcceleratingCavitySpec on a single-pass line. A programmed ring supplies the local reference), or CrabCavitySpec{T}(; ...). gamma0 is the ONE reference input; beta0 is derived from it at compile and refused by name as an input. TurnValue may drive frequency, phase, both voltages or both strengths. Length and integration settings stay fixed. Single frequency, no fringe fields, radial Bessel terms, radiation or reference-energy change." * _PTC_ELEMENT_PLACEMENT_HELP
end
