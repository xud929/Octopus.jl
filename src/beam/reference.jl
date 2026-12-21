export ReferenceParticle, reference_energy

# ---------------------------------------------------------------------------
# The reference particle (design note docs/design/machine_description.md, D12;
# API migration stage 4, ruling 18 of docs/design/api_reference_and_task_interfaces.md):
# the record of a beam's reference -- species, charge, rest energy and the
# energy under its typed key, with every derived quantity -- defined before
# `Beam` and `Lattice` (both held one until 4C), so the include order reads
# reference, Beam, Lattice. Moved verbatim from src/lattice/Lattice.jl in
# sub-batch 4A. Since 4C a lattice holds none (a design reference is saved
# machine data, whose codec checks a knob energy's roots), so `Beam` is the
# one record holding a live reference.
# ---------------------------------------------------------------------------

"""
    ReferenceParticle(; charge, mc2, E0)        # the total energy in eV
    ReferenceParticle(; charge, mc2, p0c)       # or the momentum times c in eV
    ReferenceParticle(; charge, mc2, gamma0)    # or the Lorentz factor
    ReferenceParticle(; charge, mc2, brho)      # or the magnetic rigidity B rho in T m
    ReferenceParticle(:proton; E0 = 275e9)      # a species preset: :proton, :electron, :positron

The reference particle of a beam (design D12; the richer, immutable record
of R4, `docs/design/machine_description_followups.md`, 2026-11-26): the
species as the charge in units of e and the rest energy `mc2` in eV, both
required numbers (a species preset supplies them from the named constants of
`src/constants/Constants.jl`, `PMASS_EV` and `EMASS_EV`; an ion goes through
the explicit form), and the energy as exactly ONE of `E0` (the total energy in
eV), `p0c` (the momentum times c in eV), `gamma0` (the Lorentz factor) or
`brho` (the magnetic rigidity in T m), a number or a knob expression (design
D10). Nothing is defaulted: a defaulted physics number is a silent wrong value.

Derived ONCE, in this constructor, and stored as fields of the immutable
record (MAD-X's `BEAM` keeps the same quantities on a mutable global and
recomputes them at every update; an immutable record with one constructor
cannot go stale): `E0`, `p0c`, `gamma0`, `beta0`, `brho` and `r0`, with

    gamma0 = E0 / mc2                        beta0 = sqrt((gamma0 - 1) (gamma0 + 1)) / gamma0
    p0c    = sqrt((E0 - mc2) (E0 + mc2))     brho  = p0c / (c |charge|)        [T m, p0c in eV]
    r0     = RE * ME0 / mc2                  [m, the classical radius of a unit charge of rest energy mc2]

the factored forms keeping their digits near `gamma0 = 1` (`reference_beta`,
`src/track/longitudinal.jl`; `_reference_pair_fold` is the one source of the
pair for the cavities and this record), and the other spellings inverted
exactly (`E0 = sqrt(p0c^2 + mc2^2)`, `E0 = gamma0 mc2`, `p0c = brho c |charge|`).
The typed value is stored in its own field as given and the others are derived
from it. `beta0` is not an input: at 10 GeV an electron's `beta0` is
`1 - 1.3e-9`, which nobody types. With a knob expression as the energy the
derived quantities are expression trees over it, built from the whitelisted
operations, that resolve at compile like every other parameter (a ramp is a
knob on the reference, R7); `charge` and `mc2` stay numbers, so `r0` is always
a number. The accessors `reference_beta(ref)`, `reference_gamma(ref)` and
`reference_beta_gamma(ref)` read the fields.

The key typed at construction is kept (`energy_key`: `:E0`, `:p0c`, `:gamma0`
or `:brho`): it is the stored parameter the snapshot writes (D13), so a
reference given as `p0c` round-trips to the bit, and two references compare
`==` structurally -- the same charge, mass, typed key and energy value (knob
expressions as trees); two physically equal references typed through
different keys are not `==` (compare `ref1.E0 == ref2.E0` for that).

Refused by name at construction: a non-finite or zero `charge`, or one that is
not a number; a non-finite or non-positive `mc2`, or one that is not a
number; two or more energy spellings, or none; a numeric `E0` not above `mc2`
(a reference at rest has no direction and `beta0 = 0` divides every cavity),
a `gamma0` not above 1, a non-positive or non-finite `p0c` or `brho`, or an
energy that is neither a number nor a knob expression; a species outside the
presets; `charge` or `mc2` given beside a species. A knob-given energy is
checked only when it resolves: a beam built on it refuses one not above `mc2`
by name, and a cavity's compile refuses it by name (`reference_beta`'s guard,
owner decision 11 (1), the API cleanup of 2026-12-05); only a direct read of
the derived tree (`ref.beta0` with the knob below rest) still meets the bare
`DomainError` of its `sqrt`.

Consumers: a machine saves one as design data, `data[:design_references][:NAME]`
(a knob-given energy must read knobs under the machine's or its lattices'
declared roots, checked when the snapshot is written and read; a [`Lattice`](@ref)
carried it until API migration stage 4C);
`Beam(N, policy; reference = ref)` takes `charge`, `mc2`, `E0` and `r0` from
it (resolving a knob-given energy at construction); the thin cavities take its
energy (`thin_rf_cavity(f; voltage = V, reference = ref)`, `charge`, `mc2`
and `E0`), deriving `gamma0` and `beta0` at compile (the API cleanup,
2026-12-05: `beta0` is no input).
"""
struct ReferenceParticle{E}
    charge::Float64
    mc2::Float64
    # The typed energy key as its index into `_REFERENCE_ENERGY_KEYS` (a
    # `Symbol` field would cost the record its isbits property, which the
    # numeric form keeps); read as the property `energy_key`.
    energy_index::UInt8
    E0::E
    p0c::E
    gamma0::E
    beta0::E
    brho::E
    r0::Float64
end

"""The four spellings of the energy, the key typed at construction being the stored parameter."""
const _REFERENCE_ENERGY_KEYS = (:E0, :p0c, :gamma0, :brho)
_reference_energy_index(key::Symbol) = UInt8(findfirst(==(key), _REFERENCE_ENERGY_KEYS))

# `ref.energy_key` is the typed key as a `Symbol`; every other property is a field.
Base.getproperty(ref::ReferenceParticle, s::Symbol) =
    s === :energy_key ? _REFERENCE_ENERGY_KEYS[getfield(ref, :energy_index)] : getfield(ref, s)
Base.propertynames(::ReferenceParticle) =
    (:charge, :mc2, :energy_key, :E0, :p0c, :gamma0, :beta0, :brho, :r0)

# The species presets: the charge in units of e and the rest energy, BY NAME
# from the shared constants, the energy still required (MAD-X's PARTICLE=PROTON
# convenience without its defaults). An ion is spelled through the explicit
# form. The suite pins every preset number as `===` one of the named constants.
const _REFERENCE_SPECIES = (
    proton=(charge=1.0, mc2=PMASS_EV),
    electron=(charge=-1.0, mc2=EMASS_EV),
    positron=(charge=1.0, mc2=EMASS_EV),
)

function ReferenceParticle(; charge, mc2, E0=nothing, p0c=nothing, gamma0=nothing, brho=nothing)
    # The refusals of the docstring, by name, before anything is built. An
    # OUTER constructor: the default inner one stays available to tests that
    # need a raw instance.
    (charge isa Real && isfinite(charge) && !iszero(charge)) || throw(ArgumentError(
        "ReferenceParticle: `charge` must be a finite, nonzero number of elementary " *
        "charges (1 for a proton, -1 for an electron); got $(repr(charge))"))
    (mc2 isa Real && isfinite(mc2) && mc2 > 0) || throw(ArgumentError(
        "ReferenceParticle: `mc2` must be a finite, positive rest energy in eV " *
        "(PMASS_EV for a proton, EMASS_EV for an electron); got $(repr(mc2))"))
    given = [(k, v) for (k, v) in zip(_REFERENCE_ENERGY_KEYS, (E0, p0c, gamma0, brho)) if v !== nothing]
    length(given) == 1 || throw(ArgumentError(
        "ReferenceParticle: give exactly one of `E0` (the total energy in eV), `p0c` (the " *
        "momentum times c in eV), `gamma0` (the Lorentz factor) and `brho` (the magnetic " *
        "rigidity in T m), not " *
        (isempty(given) ? "none; neither was given" :
         "$(length(given)); got " * join(("$(k) = $(repr(v))" for (k, v) in given), " and "))))
    key, value = only(given)
    q, m = Float64(charge), Float64(mc2)
    if value isa Real
        x = Float64(value)
        isfinite(x) || throw(ArgumentError(
            "ReferenceParticle: `$(key)` must be finite; got $(key) = $(repr(value))"))
        if key === :E0
            x > m || throw(ArgumentError(
                "ReferenceParticle: `E0` is the TOTAL energy in eV and must exceed " *
                "`mc2` = $(m) eV (a reference at rest has no direction and beta0 = 0 " *
                "divides every cavity); got E0 = $(repr(value))"))
        elseif key === :gamma0
            x > 1 || throw(ArgumentError(
                "ReferenceParticle: `gamma0` is the Lorentz factor and must exceed 1 (a " *
                "reference at rest has no direction and beta0 = 0 divides every cavity); " *
                "got gamma0 = $(repr(value))"))
        else
            x > 0 || throw(ArgumentError(
                "ReferenceParticle: `$(key)` must be a positive " *
                (key === :p0c ? "momentum times c in eV" : "magnetic rigidity in T m") *
                "; got $(key) = $(repr(value))"))
        end
        d = _reference_derive(q, m, key, x)
        return ReferenceParticle{Float64}(q, m, _reference_energy_index(key), d.E0, d.p0c, d.gamma0,
                                          d.beta0, d.brho, _reference_r0(m))
    end
    value isa AbstractKnobExpression || throw(ArgumentError(
        "ReferenceParticle: `$(key)` must be a number or a knob expression (@knob_expr(...)); " *
        "got $(repr(value))"))
    d = _reference_derive(q, m, key, value)
    return ReferenceParticle{AbstractKnobExpression}(q, m, _reference_energy_index(key), d.E0, d.p0c,
                                                     d.gamma0, d.beta0, d.brho, _reference_r0(m))
end

function ReferenceParticle(species::Symbol; kwargs...)
    haskey(_REFERENCE_SPECIES, species) || throw(ArgumentError(
        "ReferenceParticle: unknown species $(repr(species)); the presets are " *
        join((":$(k)" for k in keys(_REFERENCE_SPECIES)), ", ") *
        ". Spell another species through the explicit form ReferenceParticle(; charge, mc2, " *
        "E0 | p0c | gamma0 | brho)"))
    preset = _REFERENCE_SPECIES[species]
    for k in (:charge, :mc2)
        haskey(kwargs, k) && throw(ArgumentError(
            "ReferenceParticle(:$(species)): `$(k)` is fixed by the species preset " *
            "($(k) = $(preset[k])); drop it, or use the explicit form " *
            "ReferenceParticle(; charge, mc2, ...)"))
    end
    return ReferenceParticle(; charge=preset.charge, mc2=preset.mc2, kwargs...)
end

"""The classical radius of a unit charge of rest energy `mc2`, `RE * ME0 / mc2` in metres (R3)."""
_reference_r0(mc2::Float64) = RE * ME0 / mc2

"""
    _reference_derive(charge, mc2, key, value) -> (; E0, p0c, gamma0, beta0, brho)

The derived quantities of a reference from the typed energy `value` under
`key`, through `_knob_arith` and `_reference_pair_fold`, so a number gives
numbers by the formulas of `reference_gamma` and `reference_beta` (bitwise
what the accessors computed from `E0` and `mc2` before the fields existed)
and a knob expression gives expression trees over the whitelisted operations
(design D10). The typed value is returned in its own slot unchanged.
"""
function _reference_derive(charge::Float64, mc2::Float64, key::Symbol, value)
    c_q = CLIGHT * abs(charge)
    E0 = key === :E0 ? value :
         key === :p0c ? _knob_arith(:sqrt, _knob_arith(:+, _knob_arith(:*, value, value), mc2 * mc2)) :
         key === :gamma0 ? _knob_arith(:*, value, mc2) :
         begin
             p = _knob_arith(:*, value, c_q)
             _knob_arith(:sqrt, _knob_arith(:+, _knob_arith(:*, p, p), mc2 * mc2))
         end
    p0c = key === :p0c ? value :
          key === :brho ? _knob_arith(:*, value, c_q) :
          _knob_arith(:sqrt, _knob_arith(:*, _knob_arith(:-, E0, mc2), _knob_arith(:+, E0, mc2)))
    beta0, g = _reference_pair_fold(E0, mc2)
    gamma0 = key === :gamma0 ? value : g
    if key === :gamma0
        # The typed Lorentz factor is the stored one; beta0 follows from it by
        # the same factored form the pair fold uses.
        beta0 = _knob_arith(:/, _knob_arith(:sqrt, _knob_arith(:*, _knob_arith(:-, gamma0, 1),
                                                                 _knob_arith(:+, gamma0, 1))), gamma0)
    end
    brho = key === :brho ? value : _knob_arith(:/, p0c, c_q)
    return (; E0, p0c, gamma0, beta0, brho)
end

"""The energy value as typed at construction: `getfield(ref, ref.energy_key)`, a number or a knob expression."""
reference_energy(ref::ReferenceParticle) = getfield(ref, ref.energy_key)

reference_beta_gamma(ref::ReferenceParticle) = (ref.beta0, ref.gamma0)
reference_beta(ref::ReferenceParticle) = ref.beta0
reference_gamma(ref::ReferenceParticle) = ref.gamma0

"""
    _SAME_REFERENCE_RTOL

The relative bound within which two numeric references spelled through
different energy keys are one physics: the four-key conversions (`E0`, `p0c`,
`gamma0`, `brho`, through `_reference_derive`) round at most seventeen times
on a round trip, each by half an ulp of the value, so two references that
agree in `charge` and `mc2` and were derived from one energy differ in `E0`
by at most `17 u` with `u = eps(Float64)`; the second-order terms are thirty
orders below. Derived, not fitted; its measurement on the round trips is the
suite's "Beam reference: one reference spelled through the four keys ..."
(test/suite/beam_reference.jl). A runtime value since API migration stage 6
(ruling 40), where `_same_reference` decides the ramp's entrance check and the
executor's window transition.
"""
const _SAME_REFERENCE_RTOL = 17 * eps(Float64) / 2

"""
    _same_reference(a, b; rtol = _SAME_REFERENCE_RTOL) -> Bool

`true` when `a` and `b` are numeric `ReferenceParticle`s of one physics: the
same `charge` and `mc2`, exactly, and total energies `E0` within `rtol`
relative (`abs(a.E0 - b.E0) <= rtol * max(a.E0, b.E0)`). A knob-given
reference is refused by name (resolve it first): its energy is an expression,
not a value to compare. Test support through stage 5; the runtime consumers
since stage 6 (ruling 17 and ruling 40) are the ramp's entrance check in
`src/tasks/reference_program.jl` and the executor's transition, which leaves a
beam's reference object alone when the window's boundary names the same
physics.
"""
function _same_reference(a::ReferenceParticle, b::ReferenceParticle; rtol::Real=_SAME_REFERENCE_RTOL)
    (a isa ReferenceParticle{Float64} && b isa ReferenceParticle{Float64}) || throw(ArgumentError(
        "_same_reference compares numeric references; resolve a knob-given one first"))
    return a.charge == b.charge && a.mc2 == b.mc2 && abs(a.E0 - b.E0) <= rtol * max(a.E0, b.E0)
end

# Structural equality over the stored inputs: charge, mass, the typed key and
# its value (a knob expression as a tree); the derived fields follow from them.
Base.:(==)(a::ReferenceParticle, b::ReferenceParticle) =
    a.charge == b.charge && a.mc2 == b.mc2 && a.energy_key === b.energy_key &&
    reference_energy(a) == reference_energy(b)
Base.hash(a::ReferenceParticle, h::UInt) =
    hash((:reference_particle, a.charge, a.mc2, a.energy_key, reference_energy(a)), h)

function Base.show(io::IO, ref::ReferenceParticle)
    # One line, with units, the energy under its typed key:
    # ReferenceParticle(charge = 1.0, mc2 = 9.38e8 eV, E0 = 3.0e9 eV)
    key = ref.energy_key
    unit = key === :gamma0 ? "" : key === :brho ? " T m" : " eV"
    print(io, "ReferenceParticle(charge = ", ref.charge, ", mc2 = ", ref.mc2, " eV, ", key, " = ",
          reference_energy(ref), unit, ")")
end
