export ThinRFCavitySpec, ThinRFCavity, rf_strength,
       ThinAcceleratingCavitySpec, ThinAcceleratingCavity

# ---------------------------------------------------------------------------
# THIN RF cavity, without acceleration.
#
# "Thin" is a claim about the physics, not just a name. The model is ONE
# localised energy kick. `L` buys drift space so the cavity occupies its proper
# length in a lattice -- which matters now that a BeamLine computes arc
# positions from `L` -- but the kick still happens at a point, exactly as AT's
# CavityPass does. What that leaves out, stated so nobody has to discover it:
#
#   * no transit-time factor: the particle is not tracked through the field
#     while the field oscillates, so a cavity long compared with the RF
#     wavelength is not modelled;
#   * no RF focusing: a real cavity's transverse fields defocus, and here the
#     transverse coordinates are untouched by the kick;
#   * no distributed field, so no field map and no cell structure.
#
# It is the same standing as `ThinCrabCavity` next door, and the same standing
# as `ThinMultipole` against a thick magnet: correct for what it models, and
# named so the boundary is visible from the call site.
#
# Design, the four-code comparison, and why there is no reference particle:
# `docs/theory/rf_cavity_and_reference_energy.md`.
#
# THE REFERENCE ENERGY IS CONSTANT THROUGH THIS ELEMENT. That is Bmad's
# `rfcavity` rather than its `lcavity`, and the split is not redundancy: the two
# use different trig functions, so `phase = 0` means "no acceleration" in one
# and "on crest" in the other. An accelerating cavity is a separate kind, not a
# flag on this one, for exactly the reason `ref_tilt` is not a flag on `tilt`.
#
# The body is written in `TIME_ENERGY` (convention #1) and conjugated back into
# the pair Octopus tracks, because that is the pair the physics is stated in:
# #1's coordinate IS `-c dt` and its momentum IS `dE/(P0 c)`, so a cavity there
# is one line with no beta factor in it. Every beta lives in the two wrappers,
# where `lattice_hamiltonian_and_conventions.md` Section 2.2 put them. The note
# anticipated this use: one square root per conversion, "applied once per cavity
# rather than once per magnet, that is free".
# ---------------------------------------------------------------------------

"""
    ThinRFCavity{M,T}

Runtime RF cavity: a longitudinal kick between two half drifts.

Holds only **dimensionless** numbers. There is deliberately no energy here —
the reference particle owns `E0` (the beam's `reference` since API migration
stage 4; a design reference is the machine's saved data,
`data[:design_references]`), it is read once when the spec is built, and an
element that stored a second copy could disagree with it. Same discipline as
the strong-beam `kbb` and the crab cavity's `strength`.
"""
struct ThinRFCavity{M<:AbstractTrackingMethod,T<:Number} <: AbstractTrackOp
    method::M
    strength::T      # qV/(P0 c), the kick in p_t per unit sin
    k::T             # 2*pi*frequency/c
    phase::T         # radians
    L::T
    beta0::T
    gamma0::T
    # Survey channel (docs/design/survey_and_reference_channel.md). NaN means
    # "no survey": the cavity was compiled bare, outside a task line, and
    # keeps the documented s = 0 model boundary. A finite value is bound by
    # `_bind_survey` when a task compiles the line, and switches the kick to
    # the slip-corrected form: a symplectic z-shift of
    # `ds_turn * (β/β₀ - 1)` before the kick, whatever the voltage (see
    # _rf_kick). `ds_turn` is the
    # arc distance from the previous cavity kick, wrapping the turn (one
    # cavity: the full line length), so every number stays bounded at any
    # turn count and no turn counter is needed: the correction is a per-op
    # constant, identical on the fused, contextless, and direct
    # track_particle paths. The one convention this buys is that the
    # injection pass is treated as a full wrap too, misdating its slip by one
    # partial turn — a bounded, delta-dependent redefinition of the injection
    # reference time, recorded in the theory note.
    ds_turn::T
end

"""
    _velocity_slip_g(delta, pt, beta0, gamma0)

`(β - β₀)/β₀`, exactly and cancellation-free: the relative velocity excess of
an off-momentum particle. Derived by the conjugate trick from
`(1+δ)² - (1+β₀ p_t)² = p_t (2/β₀ + p_t)/γ₀²` (the same identity family as
the U14-4 `δ ↔ p_t` rewrite), so the `1/γ₀²` smallness is an explicit factor
rather than a subtraction of two numbers near 1 — full relative precision at
any energy, where the literal `β/β₀ - 1` loses everything at large `γ₀`.
Verified against BigFloat in the F16 validation testset.
"""
@inline _velocity_slip_g(delta, pt, beta0, gamma0) =
    pt * (2 / beta0 + pt) /
    (gamma0^2 * (2 + delta + beta0 * pt) * (1 + beta0 * pt))

"""
Longitudinal kick, in convention #1 where it is one line.

`p_t = dE/(P0 c)`, so an energy gain `qV sin(theta)` is `strength * sin(theta)`
with `strength = qV/(P0 c)` and nothing else, and the phase a particle sees is
`k*z1 + phase` — this is where the sandwich earns itself, since the same
expression written against the tracking coordinate would carry a stray `beta`.

**Model boundary (2026-08-05 audit, F16): the conversion is called with its
arc position `s` at the default 0**, because a runtime element has no channel
to its accumulated reference path (`turn*C + s_elem` — the same missing
survey channel as Scope B's `P0(s)`). The `z1` used here is therefore
`z/beta`, not the full `-c dt = z/beta + s*(1/beta0 - 1/beta)`: the
velocity-slip term is absent, so the slip factor a ring built from
convention-#3 maps and this cavity sees is `alpha_c` alone, missing the
`-1/gamma0^2` term — convention-#3 lattice maps carry no velocity term by
construction, and this conversion was the one place it could have entered.
Negligible when `gamma0^2 * alpha_c >> 1` (the validated EIC-class cases:
electron 10 GeV has 1/gamma0^2 = 2.6e-9); WRONG physics for moderate-energy
hadron rings — measured 1.84x synchrotron-tune error at 2.5 GeV proton with
alpha_c = 0.2, and the wrong side of transition whenever
`alpha_c < 1/gamma0^2`.

**F16 closure (2026-08-13): this boundary now applies only to a cavity
compiled bare.** A cavity compiled through a task line gets `ds_turn` bound by
`_bind_survey` — the arc distance from the previous cavity's kick, wrapping
the turn — and this same kick then advances `z` by the exact velocity slip
`ds_turn * (β/β₀ - 1)` before the conjugated body, restoring the full
`eta = alpha_c - 1/gamma0^2`. Between kicks `delta` is untouched by the
convention-#3 lattice maps, so per-segment shifts compose to exactly the
per-turn `C*(β/β₀ - 1)`; every number stays bounded at any turn count. Why a
z-shift and not an `s` argument to the conversion: a constant per-turn `s`
inside the conjugation cancels out of the one-turn dynamics entirely
(measured), and an accumulating `turn*C` one grows without bound — the
derivation, that negative measurement, and the injection-pass convention are
in docs/theory/arc_survey_and_velocity_slip.md.

**Zero voltage (F-91, fix batch 2026-10-19): the shift fires whatever the
voltage.** `_bind_survey` partitions the turn over every compiled cavity, so a
switched-off cavity's share of `C*(β/β₀ - 1)` enters here or nowhere; a
surveyed cavity at zero voltage is therefore its slip shift ALONE, and only a
cavity compiled bare at zero voltage returns its input bit for bit (the
"exactly nothing" precedent of `_misalignment_wrap`). From the F16 closure
until 2026-10-19 the zero-voltage return sat above the survey branch, and a
two-cavity ring with one cavity off closed with `eta = alpha_c -
(ds_live/C)/gamma0^2`: nu_s off by 63 % and 31 % on the F16 fixture.

Changing only the momentum by a function of the coordinate is a canonical
transformation, so the kick is symplectic, and the two wrappers are symplectic
by construction (Section 2). The composition therefore is.
"""
@inline function _rf_kick(elem::ThinRFCavity{M,T}, x, px, y, py, z, pz) where {M,T}
    # Survey-bound (F16 closure): the velocity slip enters as a symplectic
    # z-SHIFT before the kick, never as an `s` argument to the conversion.
    # The convention-#3 coordinate is a path deficit and physically does not
    # slip with velocity -- the slip lives in arrival TIME, which accumulates
    # without bound -- so a bounded-state cavity must reconcile the two by
    # advancing the z its phase reads by the time slip accumulated since the
    # previous kick, `ds_turn * (β/β₀ - 1)`. (A constant `s` inside the
    # conversion cancels out of the one-turn dynamics entirely: measured
    # nu_s stayed at the alpha_c-only value to 0.7%. The derivation and that
    # negative result: docs/theory/arc_survey_and_velocity_slip.md.) It fires
    # WHATEVER the voltage (F-91, fix batch 2026-10-19): `_bind_survey`
    # partitions the turn over every compiled cavity, live or not, so a
    # switched-off cavity's share enters here or nowhere -- the zero-voltage
    # return below sat ABOVE this branch from the F16 closure until the fix,
    # and a two-cavity ring with one cavity off closed with eta = alpha_c -
    # (ds_live/C)/gamma0^2 (nu_s off by 63 % and 31 % on the F16 fixture).
    if _has_survey(elem)
        pt0 = _pt_from_delta(pz, elem.beta0, elem.gamma0)
        z += elem.ds_turn * _velocity_slip_g(pz, pt0, elem.beta0, elem.gamma0)
    end
    # A cavity with no voltage is exactly nothing BEYOND that shift, not
    # nothing to round-off: the conversion round trip is only exact to ~4e-16,
    # so without this a switched-off cavity would perturb a lattice in the
    # last bits -- `_misalignment_wrap` and `_ref_tilt_wrap` both set the
    # precedent of returning the input untouched when there is no effect to
    # apply. Compiled bare (no survey) the input returns bit for bit, and a
    # harmon cavity at zero voltage returns here before its NaN `k` is
    # consulted, as it always did.
    iszero(elem.strength) && return (x, px, y, py, z, pz)
    # Static message, so the branch compiles as device IR (AGENTS.md rule).
    isnan(elem.k) && error("ThinRFCavitySpec(harmon=...) has no frequency until \
a task line's circumference resolves it; compile through a task line \
(TrackingTask or StrongStrongTask), or give frequency= for standalone use")
    z1, pt = convert_longitudinal(PATHLENGTH_DELTA => TIME_ENERGY, z, pz;
                                  beta0=elem.beta0, gamma0=elem.gamma0)
    pt += elem.strength * sin(elem.k * z1 + elem.phase)
    zn, pzn = convert_longitudinal(TIME_ENERGY => PATHLENGTH_DELTA, z1, pt;
                                   beta0=elem.beta0, gamma0=elem.gamma0)
    return x, px, y, py, zn, pzn
end

@inline function track_particle(::Symplectic6DMap, elem::ThinRFCavity{M,T},
                                x, px, y, py, z, pz) where {M,T}
    if iszero(elem.L)
        return _rf_kick(elem, x, px, y, py, z, pz)
    end
    # Drift-kick-drift, as AT's CavityPass does. The thin case above is the
    # exact `L = 0` limit of this, not a separate model.
    half = elem.L / 2
    x, px, y, py, z, pz = _lattice_drift(Val(false), zero(T), half, x, px, y, py, z, pz)
    x, px, y, py, z, pz = _rf_kick(elem, x, px, y, py, z, pz)
    return _lattice_drift(Val(false), zero(T), half, x, px, y, py, z, pz)
end

@inline (elem::ThinRFCavity)(x, px, y, py, z, pz) =
    track_particle(elem.method, elem, x, px, y, py, z, pz)

# Cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl):
# the instance decides -- a thick cavity's drift halves read the kicked pz.
function _cross_backend_rounding(op::ThinRFCavity)
    thick = !iszero(op.L)
    if iszero(op.strength)
        # Surveyed, the dead cavity is its slip alone (F-91, 2026-10-19): z is
        # written by `z + ds_turn g(pz)`, whose product the device fuses into
        # the add, and `g` carries two more fusable `beta0 pt` terms
        # (`_velocity_slip_g`, `_pt_from_delta`); the other five coordinates
        # are never written. Measured on the fix's probe (400 particles with
        # spread, 3 turns, ds_turn = 100 m, RTX 4500 Ada, 2026-10-19):
        # 2.0 ulps of z's scale thin and 3.0 thick at 2.5 GeV, where the shift
        # is comparable to z, so 8 and 16 declared (four times the measurement,
        # to a power of two); bitwise at 275 GeV, where the shift is 1e-4 of
        # z's ulp. Bare, it is exactly the identity.
        slip = _has_survey(op)
        if thick
            return _rounding_class(untouched=(:px, :py, :pz), ulp=(:x, :y, :z), ulp_bound=slip ? 16 : 8, ulp_bound_float32=slip ? 16 : 4,
                turns=3, regime=slip ? "a surveyed thick cavity at zero voltage" : "a bare thick cavity at zero voltage",
                why="a cavity at zero voltage is its two drift halves, the shared straight drift `_lattice_drift(Val(false))`, whose `x + px/ps0 L` the device may fuse into one fma (a LatticeMagnet's straight body spells that product unfused, `_straight_body_drift`; the cavity's halves do not)" *
                    (slip ? ", with the surveyed slip `z + ds_turn g(pz)` between them (3 ulps of z's scale measured at 2.5 GeV, ds_turn = 100 m)" : ""))
        end
        slip && return _rounding_class(untouched=(:x, :px, :y, :py, :pz), ulp=(:z,), ulp_bound=16, ulp_bound_float32=16,
            turns=3, regime="a surveyed thin cavity at zero voltage",
            why="a surveyed cavity at zero voltage is its slip alone: `z + ds_turn g(pz)`, the product fused into the add on the device and the `beta0 pt` terms of g likewise (3 ulps of z's scale over 3 turns on 10000 particles at 2.5 GeV, ds_turn = 100 m, 2 on 400; bitwise at 275 GeV); x, px, y, py, pz are never written")
        return _rounding_class(untouched=_COORDINATE_NAMES, ulp_bound_float32=0, turns=3, regime="a bare thin cavity at zero voltage: the identity",
                               why="a bare thin cavity at zero voltage: the identity")
    end
    return _rounding_class(untouched=thick ? (:px, :py) : (:x, :px, :y, :py),
                           ulp=thick ? (:x, :y, :z, :pz) : (:z, :pz), ulp_bound=thick ? 8 : 16, ulp_bound_float32=thick ? 8 : 16,
        turns=3, regime=thick ? "a thick cavity at nonzero voltage" : "a thin cavity at nonzero voltage",
        why="the kick `pt += V sin(k z1 + phase)` on each backend's libm (935 of 1e5 particles part in pz by one ulp; 3 ulps of pz's scale thin and 2 thick over 3 turns on 10000 particles) and z through the kicked particle's velocity in the conversion back to path length (25 of 1e5); a surveyed cavity adds the slip `ds_turn g(pz)` to z before the kick; " *
            (thick ? "the drift halves read the kicked pz into x and y; px, py are never written" :
                     "x, px, y, py are never written"))
end

# No context-aware method is defined: with the arc argument in difference
# form the slip correction is a per-op CONSTANT, so the generic
# AbstractTrackOp ctx fallback (which drops ctx and calls the contextless op)
# is exactly right, and every path — fused, contextless track!, direct
# track_particle — computes the same corrected kick. This is deliberate: an
# earlier draft read ctx.turn to special-case the injection pass, which made
# the raw track! path (whose default TrackingContext pins turn = 0) silently
# wrong instead of merely conventionally offset. See the design note §3c.

"""
    rf_strength(; voltage, e0, charge = 1, beta0)

The dimensionless cavity strength `qV/(P0 c)`, with `P0 c = beta0 * E0`.

This is the one place a voltage meets an energy. Keeping it in a named function
rather than inline at each call site is the point: it is the single read of
`E0`, so it is the single place the coupling is visible. The result is a
**snapshot** — change the beam energy afterwards and the strength does not
follow, exactly as `kbb` behaves today.

`voltage` in volts, `e0` in eV, `charge` in units of the elementary charge.
"""
rf_strength(; voltage, e0, charge=1, beta0) = charge * voltage / (beta0 * e0)

# An abstract type rather than a bare function, matching PatchSpec, SBendSpec
# and BeamLine: the metadata registry keys friendly constructors by type. `T`
# is the typed form's number type (one precision rule for every kind, owner
# decision 2026-10-16).
abstract type ThinRFCavitySpec{T} end

"""
    ThinRFCavitySpec(frequency; strength, gamma0, phase=0, L=0)
    ThinRFCavitySpec(frequency; voltage, e0, mc2, charge=1, phase=0, L=0)
    ThinRFCavitySpec(frequency; strength | voltage, reference, phase=0, L=0)
    ThinRFCavitySpec(frequency; ..., phase_noise=nothing, strength_noise=nothing)
    ThinRFCavitySpec{T}(frequency; ...)

A **thin** RF cavity **without acceleration** — Bmad's `rfcavity`, not its
`lcavity`, and a single localised kick rather than a field integrated along the
cavity.
The reference energy is constant through it, which is what a storage ring wants
and what closes the longitudinal plane so there is a synchrotron tune to speak
of.

Conventions follow `ThinCrabCavity`, deliberately, so that `phase` means one
thing across every RF element in a lattice:

- `frequency` in **Hz** (not MAD-X's MHz),
- `phase` in **radians** (not MAD-X's units of 2π, Bmad's rad/2π, or elegant's
  degrees),
- the argument is `k*z₁ + phase`, **additive**, with `z₁` the TIME_ENERGY
  coordinate (`z/β` in the tracked convention) — this coincides with
  `ThinCrabCavity`'s `k*z` only at `β = 1`; at 2.5 GeV proton and `z = 7 mm`
  the two differ by 4.6e-3 rad.

Model boundaries, stated so they are visible from the call site: no
transit-time factor and no RF focusing (see `L`). The velocity-slip boundary
is **conditional** since the F16 closure (2026-08-14): compiled *bare*, the
cavity has no velocity-slip term and closes a ring with `alpha_c` alone,
missing `-1/gamma0²`; compiled *through a task line*, it is bound to the
geometric survey and applies the exact slip as a symplectic z-shift before
its kick, closing the ring with the full `eta = alpha_c - 1/gamma0²`
(`docs/theory/arc_survey_and_velocity_slip.md`). The shift fires whatever the
voltage: a survey-bound cavity at zero voltage is its slip share alone, and
only a bare cavity at zero voltage is exactly the identity (F-91, 2026-10-19).

`phase_noise` and `strength_noise` declare turn-by-turn modulation, by the
same `TurnModulated` wrap the crab cavity uses
(`docs/design/turn_modulation.md`): each is `nothing` (inactive, the default)
or ONE rule, `WhiteNoise(sigma; rng_id)`, `PinkNoise(sigma; rng_id, octaves)`,
`TurnTable(offsets; name)` or `SpectralNoise(sigma, band, spectrum; rng_id,
turns)`, which resolves to a `TurnTable` when the line compiles, whose
realised per-turn value -- an offset in
rad added to the phase; a dimensionless RELATIVE factor `d` on the strength,
realised as `strength (1 + d)`, so a relative voltage jitter's rms IS the
rule's sigma and a table holds relative factors (relative, 2026-10-15) -- is
applied once per turn by the wrap that
`compile_runtime` builds around the nominal cavity, never by the kernel. The
phase and the strength are scalars, so a tuple is refused. The nominal values
stored here are never changed by a rule, and the survey binding (`ds_turn`, a
harmon cavity's `k`) is carried into every realised cavity.

**One reference input** (owner decisions 4 and 6, 2026-12-05): the cavity
takes `gamma0` beside `strength`, or the energy beside `voltage` (`e0` with
`mc2`), or `reference = ReferenceParticle(...)` on either, and derives `beta0 =
√((γ₀-1)(γ₀+1))/γ₀` from it when it is compiled; the compiled cavity keeps
both. `beta0` is never an input: near the speed of light it is ill-conditioned
(about 0.5 % in `gamma0` at 275 GeV in Float32), and a pair typed by hand can
describe two particles. The `beta0` plus `gamma0` spelling, and `beta0` alone,
are refused by name with the replacement ("removed in the API cleanup"), on
every route into the stored reference: this constructor, the flexible form
`ElementSpec{:thin_rf_cavity}(; ...)`, an assignment or placement override
named `beta0`, and the TOML snapshot reader. The only value check left on the
reference is `gamma0 >= 1`, run on numbers here and on the value the compile
reads (a knob-given energy or `gamma0` is refused there by name when it
resolves below the rest energy).

`gamma0` names an energy, not a particle. Built with `reference =
ReferenceParticle(...)`, the strength route also stores the reference's
particle, `mc2` and `charge`, beside `gamma0` (the owner's answer 11 of
2026-12-08). The same keys given directly, `mc2` (and `charge`, default 1)
beside `strength` and `gamma0`, are that STORED FORM, accepted so that a
snapshot, the class form and a keyword rebuild read back what was stored; it
is documented as the stored form only, and `reference = ReferenceParticle(...)`
is the spelling to write (the owner's answer 9 of 2026-12-08 at plan step 9's interview). Neither enters the map;
the beam check reads them: under `execute!(task, beam)` a cavity declaring a
particle is held to the executing beam's species as well as its energy,
refused by name otherwise (`_cavity_declared_species`, src/tasks/Tasks.jl). A
bare `gamma0` (no `mc2`) is held to the beam's Lorentz factor only: a 275 GeV
proton cavity's `gamma0 = 293.1` fits an electron beam of that gamma, the
documented gap of the flat energy-only spelling. On the strength route `e0` is
refused by name (its energy is `gamma0`), and so are `mc2` or `charge`
without `gamma0` and `charge` without `mc2`, here, at an override door and at
compile.

The second form is the friendly one: give a voltage and the beam's `e0`/`mc2`.
Since API migration stage 6 (ruling 36) the spec stores these PHYSICAL INPUTS
as given, `voltage`, `e0`, `mc2` and `charge`, and the compile derives the
dimensionless `strength` and the `(β₀, γ₀)` pair from them by the arithmetic the
constructor applied before, in the inputs' own precision, so the compiled
cavity is bit for bit the strength-built one (the first form, which stores
`strength` and `gamma0` as fixed inputs and derives `beta0` from `gamma0` by
the same arithmetic). **The energy is an input the compile reads
once**, never a second field that could disagree with the kick. A `voltage`
given ALONE, with none of `e0`, `mc2`, `charge`, `gamma0` or
`reference`, is the PHYSICAL-INPUT form (ruling 42): its reference is the
executing beam's current reference under `execute!(task, beam)`, or the compile
context `compile_runtime(spec; reference = ReferenceParticle(...))`, refused by
name without either; a cavity that declares its own reference refuses that
keyword, and `charge` beside the bare `voltage` is refused by name, so nothing
takes precedence silently.

Reference particle (design D12, `docs/design/machine_description.md`):
`reference = ReferenceParticle(; charge, mc2, E0 | p0c)` stands in for the
flat reference keywords on either route -- for `gamma0` beside
`strength`, for `e0`, `mc2` and `charge` beside `voltage` -- and the spec
stores what a flat call with the reference's numbers stores (its `E0`, `mc2`
and `charge` as the voltage route's inputs, its `gamma0`, `mc2` and `charge` on
the strength route), so the compiled cavity is a flat call's bit for bit (an
untyped all-Float32 flat call derives in Float32 where the reference's numbers
derive in Float64, both compiling in Float64); the reference object itself is
not stored. A flat reference keyword given beside `reference` is refused by
name, whatever its value, and so is a `reference` that is not a
`ReferenceParticle`. The flat keywords stay accepted on their own; `e0` is read
on the `voltage` route only, and one given without `voltage` is refused by name
rather than ignored (2026-11-25; before that it built with the keyword unread);
`mc2` and `charge` without `voltage` are the strength route's particle, above.

```julia
ThinRFCavitySpec(400.8e6; voltage = 12e6,
                 reference = ReferenceParticle(; charge = 1, mc2 = PMASS_EV, E0 = 275e9))
```

Numeric type: the untyped form stores its parameters at their promoted type,
and the compiled cavity is `numeric_type(spec)` -- the promotion over a
`Float64` floor, so `Float32` inputs compile to a `Float64` cavity, a dual or
complex `strength` to its type, and nothing is narrowed. `ThinRFCavitySpec{T}`
is the typed form every kind has (one precision rule, owner decision
2026-10-16): `ThinRFCavitySpec{Float32}(frequency; ...)` stores
`numeric_type = Float32` and compiles the Float32 cavity, where a `Float64`
turn table is refused rather than promoted, as on the crab cavity. A beam whose
element type differs from the cavity's is refused by name when a task compiles
the line (`_required_beam_eltype`, `src/track/Track.jl`): a `Float32` beam goes
through `ThinRFCavitySpec{Float32}`, a `Float64` beam through the untyped form.

```julia
ThinRFCavitySpec(400.8e6; voltage = 12e6, e0 = 275e9, mc2 = PMASS_EV)
```

Importing from another code? The phase conversions are in
`docs/theory/rf_cavity_and_reference_energy.md` §4. MAD-X's `LAG` and Bmad's
`phi0` differ by half a turn from each other before any unit change.

Knob expressions (design D10, `docs/design/machine_description.md`):
`frequency`, `strength`, `phase`, `L`, `gamma0`, `voltage`, `e0` and
`mc2` accept a knob expression. A number is converted as before; an expression
is stored and resolves at compile, where `beta0` is derived from the resolved
`gamma0` (or from the resolved energy on the voltage route). The eager checks --
a positive frequency, `gamma0 >= 1` -- run on numbers here, and the compile
constructor repeats them by name on the values it reads
(`_check_cavity_at_compile`, `_beta_from_gamma`), so a knob resolving out of
range, or a flexible-form literal never checked here, is refused at
`compile_runtime` and never tracks (stage 2 review of unit C, finding 3: until
then a knob frequency of -1 compiled and tracked; decision 11 (1) of
2026-12-05: a knob energy below the rest energy died in the derived tree's
`sqrt` with a bare `DomainError`). `harmon` is refused as an expression, by name.

The stored reference keys (`gamma0`; `e0`, `mc2`, `charge`):
$(_REFERENCE_KEY_NOTHING_RULE)
"""
function ThinRFCavitySpec(frequency; numeric_type=nothing, kwargs...)
    # A positional convenience (stage 1): `frequency` given twice, or beside
    # `harmon`, is refused by name, as the keyword form refuses the pair.
    _refuse_positional_duplicate("ThinRFCavitySpec", :frequency, kwargs)
    _refuse_rf_harmon_beside_frequency("ThinRFCavitySpec", kwargs)
    numeric_type === nothing || return ThinRFCavitySpec{numeric_type}(frequency; kwargs...)
    return ElementSpec{:thin_rf_cavity}(_spec_params(; _rf_cavity_params(frequency; kwargs...)...))
end

# The typed form: the same derivation, then `numeric_type = T` stored and the
# floating-point parameters as `T` (`_typed_spec_params`), so the cavity
# compiles in `T`.
function (::Type{ThinRFCavitySpec{T}})(frequency; kwargs...) where {T}
    _refuse_positional_duplicate("ThinRFCavitySpec{$(T)}", :frequency, kwargs)
    _refuse_rf_harmon_beside_frequency("ThinRFCavitySpec{$(T)}", kwargs)
    return ElementSpec{:thin_rf_cavity}(_typed_cavity_params(T, _rf_cavity_params(frequency; kwargs...)))
end

"""
    _cavity_eltype(values...)

The element type of a cavity's stored parameters: `float` of the promotion of
the numeric values, the rule the folds always applied, with knob expressions
left out (they resolve at compile; design D10). `Float64` when every value is
an expression.
"""
function _cavity_eltype(values...)
    numeric = Tuple(v for v in values if !(v isa AbstractKnobExpression))
    isempty(numeric) && return Float64
    return float(promote_type(map(typeof, numeric)...))
end

"""
    _reference_pair_fold(e0, mc2; source = nothing) -> (beta0, gamma0)

`reference_beta_gamma(e0, mc2)` for numbers (the same arithmetic: `gamma0 =
e0 / mc2`, then `_beta_from_gamma`, whose refusal of a reference below its rest
energy names `source` when one is given); with a knob expression in either,
the same derivation as whitelisted expression trees (`_beta_from_gamma_fold`),
consistent by construction and resolving at compile (design D10). The thin
cavities no longer store the tree (owner decision 4, 2026-12-05): they store
`e0`, `mc2` or `gamma0` and derive at compile from the resolved numbers, so a
knob energy below the rest energy is refused there by name, never in the
tree's `sqrt` (decision 11 (1)); a `ReferenceParticle` built on a knob energy
still holds the trees (`_reference_derive`).
"""
function _reference_pair_fold(e0, mc2; source=nothing)
    g = (e0 isa AbstractKnobExpression || mc2 isa AbstractKnobExpression) ?
        _knob_arith(:/, e0, mc2) : reference_gamma(e0, mc2)
    return _beta_from_gamma_fold(g; source=source, energy=(e0, mc2)), g
end

"""
    _beta_from_gamma_fold(gamma0; source = nothing, energy = nothing) -> beta0

`_beta_from_gamma(gamma0; source, energy)` for a number (its by-name refusal
below 1 included); for a knob expression the same `sqrt((g - 1) * (g + 1)) / g`
as a whitelisted expression tree, which resolves (and is refused by its
consumer) at compile.
"""
function _beta_from_gamma_fold(g; source=nothing, energy=nothing)
    g isa AbstractKnobExpression || return _beta_from_gamma(g; source=source, energy=energy)
    return _knob_arith(:/, _knob_arith(:sqrt, _knob_arith(:*, _knob_arith(:-, g, 1), _knob_arith(:+, g, 1))), g)
end

"""
    _rf_strength_fold(voltage, e0, charge, beta0)

`rf_strength(; voltage, e0, charge, beta0)` for numbers; the same
`charge * voltage / (beta0 * e0)` as an expression tree when any operand is a
knob expression (design D10).
"""
_rf_strength_fold(voltage, e0, charge, beta0) =
    any(v -> v isa AbstractKnobExpression, (voltage, e0, charge, beta0)) ?
        _knob_arith(:/, _knob_arith(:*, charge, voltage), _knob_arith(:*, beta0, e0)) :
        rf_strength(; voltage=voltage, e0=e0, charge=charge, beta0=beta0)

# ---------------------------------------------------------------------------
# The voltage route's STORED form (API migration stage 6, ruling 36 of
# docs/design/api_reference_and_task_interfaces.md): the physical inputs
# `voltage`, `e0`, `mc2` and `charge` as they were given, and the normalized
# triple `(strength, beta0, gamma0)` derived at COMPILE by the same functions,
# operands and order the construction fold applied (`_reference_pair_fold`,
# `_rf_strength_fold`), so the compiled cavity is bit for bit the one the fold
# stored before stage 6 and the one the strength-built twin compiles now (the
# constructor still derives the triple once, to run the eager checks on it,
# and discards it). A spec given `strength` and `gamma0` keeps its
# fixed-input semantics; its `beta0` is derived from `gamma0` at compile (owner
# decision 4, 2026-12-05; until then the strength route stored a typed pair).
# The inputs are stored at the
# precision they were given in, the typed form `Spec{T}` included
# (`_typed_cavity_params`): the derivation happens in that precision and the
# result is rounded to `T`, exactly as the typed form rounded the stored triple.
#
# The PHYSICAL-INPUT form (ruling 42): `voltage` alone, with none of `e0`,
# `mc2`, `charge`, `gamma0`, `reference`, stores the voltage and takes
# its reference at compile from the context, `_REFERENCE_CONTEXT`
# (src/knowledge/Knowledge.jl): the executing beam's current reference under
# `execute!(task, beam)`, or `compile_runtime(spec; reference = ...)`; refused
# by name without one, and a cavity that declares its own reference refuses
# the context keyword, so nothing takes precedence silently.
# ---------------------------------------------------------------------------
const _RF_PHYSICAL_INPUT_KEYS = (:voltage, :e0, :mc2, :charge)
const _RF_NORMALIZED_KEYS = (:strength, :gamma0)
# The keys the typed form and the snapshot keep at the precision they were given
# in: the voltage route's physical inputs and the strength route's one
# reference input `gamma0` (owner decision 4, 2026-12-05), the numbers the
# compile derives `beta0` from in their own precision before rounding to `T`,
# so a strength-built `Spec{Float32}` given a Float64 `gamma0` compiles the
# voltage-built twin's pair bit for bit.
const _RF_GIVEN_PRECISION_KEYS = (_RF_PHYSICAL_INPUT_KEYS..., :gamma0)

# ---------------------------------------------------------------------------
# ONE reference input (owner decisions 4 and 6, 2026-12-05). The two thin
# cavities take `gamma0` beside `strength`, or the energy beside `voltage`
# (`e0` with `mc2`), or `reference = ReferenceParticle(...)` on either, and
# derive `beta0` at compile (`_rf_normalized`, `_beta_from_gamma`). `beta0` is
# no input any more: the `beta0` plus `gamma0` spelling and `beta0` alone are
# refused by name, with the replacement written out, on EVERY route into a
# cavity's stored reference, before anything is built:
#   * the friendly constructors, untyped and `{T}`, positional and keyword,
#     the harmon keyword form (`_rf_cavity_params`, `_accelerating_cavity_params`);
#   * every other route into a stored parameter or an override -- the
#     flexible form `ElementSpec{kind}(...)` (the snapshot reader's element
#     tables, `resolve_knobs` rebuilds and the class form build through it), an
#     assignment, a placement override, `with_overrides`, `set_param!`, a
#     `LineEntry`'s overrides, the snapshot reader's element tables and member
#     overrides, the writer and the compile -- through the one table of removed
#     stored keys, `_REMOVED_STORED_KEYS` (src/knowledge/Knowledge.jl), where
#     `beta0` is registered below for each kind (plan step 4, 2026-12-06).
# ---------------------------------------------------------------------------
const _ONE_REFERENCE_CAVITY_KINDS = (:thin_rf_cavity, :thin_accelerating_cavity)
for k in _ONE_REFERENCE_CAVITY_KINDS
    _register_removed_stored_key!(k, :beta0,
        "gamma0 = 1/sqrt((1 - beta0)(1 + beta0)) in place of `beta0` on a strength-built cavity (a voltage-built " *
        "one derives both from its energy, e0 with mc2, and stores neither): a thin cavity takes ONE reference " *
        "input and derives beta0 from it at compile (owner decision 4)")
end
# The value-specific remedy of a stored `beta0` (`_removed_stored_key_message`): the `gamma0` it implies, or
# the `gamma0` stored beside it.
_removed_stored_key_here(::Val, ::Val{:beta0}, value, siblings) =
    "gamma0 = " * _replacement_gamma0(value, siblings isa AbstractDict ? get(siblings, :gamma0, _NOT_GIVEN) : _NOT_GIVEN)

"""
    _removed_beta0_message(source, beta0, gamma0, remedy) -> String

The refusal of the removed reference spellings of the thin cavities (owner
decision 6, 2026-12-05): names the spelling met (`beta0` plus `gamma0`, or
`beta0` alone, or `beta0` beside `voltage` or `reference`), writes the
replacement out (`remedy`, a call or an assignment with `gamma0 = <value>`),
and says why. `gamma0` is `_NOT_GIVEN` when the spelling carried none; then the
replacement's value is `1/sqrt((1 - beta0)(1 + beta0))` evaluated on a numeric
`beta0` in (0, 1), the formula otherwise; `beta0` is `_NOT_GIVEN` when the route
does not see the value (an assignment's guard).
"""
function _removed_beta0_message(source::AbstractString, beta0, gamma0, remedy::AbstractString;
                                beside::AbstractString="")
    value = _given(beta0) ? " (beta0 = $(repr(beta0))" * (_given(gamma0) ? ", gamma0 = $(repr(gamma0)))" : ")") : ""
    spelling = _given(gamma0) ? "the `beta0` plus `gamma0` spelling" * value :
               isempty(beside) ? "`beta0`" * value : "`beta0` beside `$(beside)`" * value
    return "$(source): $(spelling) was $(_REMOVED_IN_API_CLEANUP). A thin " *
           "cavity takes ONE reference input, `gamma0` beside `strength`, or the energy beside `voltage` (`e0` " *
           "with `mc2`), or `reference = ReferenceParticle(; charge, mc2, E0 | p0c)` on either, and derives " *
           "beta0 = sqrt((gamma0 - 1)(gamma0 + 1))/gamma0 from it when it is compiled (owner decision 4): beta0 " *
           "near the speed of light is an ill-conditioned input (about 0.5 % in gamma0 at 275 GeV in Float32), " *
           "and a pair typed by hand can describe two particles. Write " * remedy
end

# The replacement value of `gamma0` for a removed spelling: the given `gamma0`,
# else the value `beta0` implies (written out for a number in (0, 1)).
function _replacement_gamma0(beta0, gamma0)
    _given(gamma0) && return repr(gamma0)
    if beta0 isa Real && !(beta0 isa Bool) && 0 < beta0 < 1
        b = Float64(beta0)
        return "$(inv(sqrt((1 - b) * (1 + b)))) (1/sqrt((1 - beta0)(1 + beta0)) for beta0 = $(beta0))"
    end
    return "1/sqrt((1 - beta0)(1 + beta0))"
end

"""
    _refuse_removed_beta0(source, beta0, gamma0, voltage, reference)

The constructors' refusal of the removed spellings, run FIRST, before any
derivation or construction: `beta0` given at all (with `gamma0` or alone,
`nothing` included -- presence is read, `_given`). The replacement follows the
route the call took: `strength` with `gamma0`, or `voltage` with the energy.
"""
function _refuse_removed_beta0(source::AbstractString, beta0, gamma0, voltage, reference)
    _given(beta0) || return nothing
    beside = reference !== nothing ? "reference" : voltage !== nothing ? "voltage" : ""
    remedy = voltage === nothing ?
        "$(source)(frequency; strength, gamma0 = $(_replacement_gamma0(beta0, gamma0)), ...) without `beta0`, or " *
        "$(source)(frequency; strength, reference = ReferenceParticle(...))" :
        "$(source)(frequency; voltage, e0, mc2, ...) without `beta0` (beta0 and gamma0 are derived from the " *
        "energy), or $(source)(frequency; voltage, reference = ReferenceParticle(...))"
    throw(ArgumentError(_removed_beta0_message(source, beta0, gamma0, remedy; beside)))
end

"""
    _rf_physical_input_form(source, voltage, reference; strength, gamma0, e0, mc2, charge) -> Bool

Whether a cavity constructor call is the physical-input form: `voltage` given
and nothing else of the two reference spellings. `charge` beside the bare
`voltage` is refused by name (the reference the form takes at compile carries
the charge; a second spelling is a second place to be wrong); `strength`
or `gamma0` beside it fall through to the voltage route's own
refusals, which name them.
"""
function _rf_physical_input_form(source::AbstractString, voltage, reference;
                                 strength, gamma0, e0, mc2, charge)
    (voltage === nothing || reference !== nothing) && return false
    (_given(e0) || _given(mc2) || _given(gamma0) || strength !== nothing) && return false
    _given(charge) && throw(ArgumentError(
        "$(source): `charge` was given with `voltage` but without `e0` and `mc2`. The physical-input form \
         is `voltage` alone: it takes `charge`, `e0` and `mc2` from the executing beam's reference (or \
         from compile_runtime(spec; reference = ReferenceParticle(...))). Give `e0` and `mc2` with \
         `charge`, or `reference = ReferenceParticle(; charge, mc2, E0 | p0c)`, or drop `charge`"))
    return true
end

"""
    _typed_cavity_params(T, params::NamedTuple) -> Dict{Symbol,Any}

`_typed_spec_params(T; params...)` with the voltage route's physical inputs
and the strength route's `gamma0` left at the precision they were given in
(stage 6; `gamma0` since owner decision 4, 2026-12-05, `_RF_GIVEN_PRECISION_KEYS`):
the compile derives the normalized triple from them in THAT precision and
rounds the result to `T`, exactly as the construction fold derived in the
inputs' precision and the typed form rounded the stored triple; converting the
inputs to `T` first would derive in `T` and move the last bits of a `Float32`
cavity.
"""
function _typed_cavity_params(::Type{T}, p::NamedTuple) where {T}
    rest = (; (k => v for (k, v) in pairs(p) if !(k in _RF_GIVEN_PRECISION_KEYS))...)
    d = _typed_spec_params(T; rest...)
    for k in _RF_GIVEN_PRECISION_KEYS
        haskey(p, k) && (d[k] = p[k])
    end
    return d
end

"""
    _stored_reference_input(T, x) -> x or T(x)

The ONE rule by which an untyped cavity constructor stores the strength
route's reference input `gamma0` (plan step 8, fix unit FX-CV2, reviewer lead
R1b-4), read by the thin cavities (`_rf_cavity_params`,
`_accelerating_cavity_params`) and the PTC finite-length cavities
(`_ptc_cavity_reference`): a floating-point number at the precision it was
GIVEN in, as the voltage route's inputs and the typed forms keep theirs
(`_RF_GIVEN_PRECISION_KEYS`), a knob expression as given, any other real
converted to `T` (the thin cavity's storage type, `Float64` for the PTC
kinds' floor). Until then the thin cavities converted a `Float32` `gamma0` to
their `Float64` storage type and the PTC twin kept it, so the same spelling
compiled two ways and the beam-versus-cavity check, which allows the rounding
of the precision a reference was given in (`_declared_reference_eps`), refused
the thin cavity and accepted the PTC one. Kept as given, the compile derives
`beta0` in that precision and rounds once to the cavity's type (the thin
Float32-`gamma0` spelling's `beta0` moved by about 2e-8 relative, to the PTC
twin's value).
"""
_stored_reference_input(::Type{T}, x) where {T} =
    (x isa AbstractFloat || x isa AbstractKnobExpression) ? x : _as_number_or_expression(T, x)

# The physical-input form takes the compile's reference context (`compile_runtime(spec; reference)`,
# src/knowledge/Knowledge.jl); every other spelling of the two kinds declares its own reference.
_takes_reference_context(spec::Union{ElementSpec{:thin_rf_cavity},ElementSpec{:thin_accelerating_cavity}}) =
    hasparam(spec, :voltage) && !hasparam(spec, :e0)
# The flat reference keywords `reference = ReferenceParticle(...)` stands in for (`_fold_reference`): the
# class form drops a template's stored ones when `reference` is given (`_derive_spec`, src/elements/templates.jl).
const _RF_REFERENCE_KEYWORDS = (:gamma0, :e0, :mc2, :charge)
_class_form_reference_keys(::Union{Val{:thin_rf_cavity},Val{:thin_accelerating_cavity}}) = _RF_REFERENCE_KEYWORDS
# The snapshot keeps these keys at the precision they were given in, never re-narrowed by the element's
# `numeric_type` (`_toml_element_table`, `_toml_decode_element`, src/lattice/toml.jl): a Float64 input
# prints plain, a narrower one in the typed-value form `{ type = "Float32", value = ... }` and reads back
# in that type, so the compile derives from the inputs as the construction did (review lead R6-2).
_toml_given_precision_keys(::Union{Val{:thin_rf_cavity},Val{:thin_accelerating_cavity}}) = _RF_GIVEN_PRECISION_KEYS

"""
    _rf_normalized(source, spec) -> (strength, beta0, gamma0)

The normalized triple the compile reads (stage 6; owner decision 4,
2026-12-05): for a strength-built spec its stored `strength` and `gamma0`,
with `beta0` derived from `gamma0` (`_beta_from_gamma`, in the stored value's
precision, as the voltage route derives in its inputs'); for the voltage
route the construction fold's derivation on the stored physical inputs
(`_reference_pair_fold`, `_rf_strength_fold`: the same functions, operands
and order, so the result is bit for bit the number the fold stored before
stage 6). A reference below its rest energy (a knob-given energy or `gamma0`
resolving below it, decision 11 (1)) is refused here by name, never in a
`sqrt`; a knob expression that reaches the compile unresolved is refused where
`T(expression)` refuses it, as before. The physical-input form takes `e0`,
`mc2` and `charge` from the reference in scope (`_reference_context`), refused
by name without one. Refused by name as well: a stored `beta0` (a dictionary
mutated past every guarded route, `set_param!` or the raw `params` -- the
removed spelling, decision 6), both spellings or neither (a flexible form),
and a reference key the stored route does not read (`gamma0` beside `voltage`,
`e0` beside `strength`, `mc2`/`charge` on the physical-input form without `e0`,
the strength route's particle without `gamma0` or `charge` without `mc2`): a
second spelling of the reference read by nothing. The strength route's `mc2`
and `charge` (the particle, the owner's answer 11 of 2026-12-08) are not read
here: they enter no number of the map, only the species the beam check holds.
"""
function _rf_normalized(source::AbstractString, spec::ElementSpec)
    # A stored `beta0` (the removed spelling) is refused by the one table,
    # `_REMOVED_STORED_KEYS`, which `compile_runtime` reads first; this is the
    # same check for a direct call of the runtime constructor on a dictionary
    # mutated past every door (plan step 4's review, lead R1-10: the thin
    # cavities had kept a table-free copy, the PTC twin none).
    _refuse_removed_stored_keys(kind(spec), getfield(spec, :params); source=source)
    stray = _rf_stray_reference_message(source, k -> hasparam(spec, k))
    stray === nothing || throw(ArgumentError(stray))
    if hasparam(spec, :voltage)
        voltage = param(spec, :voltage)
        if hasparam(spec, :e0)
            e0 = param(spec, :e0)
            mc2 = _declared_param(spec, :mc2)
            charge = getparam(spec, :charge, 1)
        else
            ref = _reference_context(source)
            e0, mc2, charge = ref.E0, ref.mc2, ref.charge
        end
        beta0, gamma0 = _reference_pair_fold(e0, mc2; source=source)
        return _rf_strength_fold(voltage, e0, charge, beta0), beta0, gamma0
    end
    hasparam(spec, :strength) || throw(ArgumentError(
        "$(source): the element stores neither `strength` (with `gamma0`) nor `voltage`; the \
         runtime constructor needs one of the two forms, ElementSpec{:$(kind(spec))}(; strength, gamma0, \
         ...) or (; voltage, e0, mc2, charge, ...), or `voltage` alone for the physical-input form"))
    gamma0 = _declared_param(spec, :gamma0)
    return param(spec, :strength), _beta_from_gamma_fold(gamma0; source=source), gamma0
end

"""
    _rf_stray_reference_message(source, has) -> Union{Nothing,String}

The thin cavities' rule for a reference key the stored route never reads, ONE
function for the compile (`_rf_normalized`) and for the door of every override
route (`_stray_override_message`, run by `_reject_stray_override`,
src/elements/beam_line.jl): `has(key)` answers whether the parameters the spec
or placement compiles hold `key`. Refused: `voltage` beside `strength` (two
spellings of one kick); `gamma0` beside `voltage` (the voltage route derives
it from its energy); `mc2` or `charge` beside `voltage` without `e0` (the
physical-input form takes them from the reference in scope); `e0` beside
`strength` (read on the voltage route only), and the strength route's
particle without its `gamma0` or `charge` without `mc2`
(`_strength_route_particle_message`; `mc2` and `charge` beside `strength` and
`gamma0` are the particle the beam check reads, the owner's answer 11 of
2026-12-08). `nothing` when
none applies -- a spec holding neither `strength` nor `voltage` is the
compile's own refusal, not a stray key.
"""
function _rf_stray_reference_message(source::AbstractString, has)
    if has(:voltage)
        has(:strength) && return "$(source): the element stores both `voltage` and `strength`, two spellings \
            of one kick; the compile takes neither silently. Store the voltage route (voltage, e0, mc2, \
            charge) or the strength route (strength, gamma0), not both"
        has(:gamma0) && return "$(source): the element stores both `voltage` and `gamma0`; the voltage route \
            derives gamma0 (and beta0) from its energy, `e0`/`mc2` or the reference in scope, so the stored \
            gamma0 would be read by nothing. Store the voltage route (voltage, e0, mc2, charge) or the \
            strength route (strength, gamma0), not both"
        has(:e0) && return nothing
        stray = [k for k in (:mc2, :charge) if has(k)]
        isempty(stray) && return nothing
        return "$(source): the element stores `voltage` and " * join(("`$k`" for k in stray), " and ") *
               " without `e0`: the physical-input form (`voltage` alone) takes e0, mc2 and charge from the \
                reference in scope, so the stored value would be read by nothing. Store e0 and mc2 beside \
                them (the voltage route), or drop them; one assignment at a time is judged as it lands, so \
                assign `e0` first, or give the keys together (`with_overrides`, a snapshot's overrides)"
    end
    has(:strength) || return nothing
    has(:e0) && return "$(source): the element stores `strength` with " *
           join(("`$k`" for k in (:e0, :mc2, :charge) if has(k)), ", ") *
           "; e0 is read on the voltage route only, the strength route's energy being gamma0, so on the \
            strength route it would be read by nothing. Store the strength route (strength, gamma0, and the \
            particle's mc2 and charge) or the voltage route (voltage, e0, mc2, charge), not a mix"
    return _strength_route_particle_message(source, has, "strength")
end

"""
    _strength_route_particle_message(source, has, stext) -> Union{Nothing,String}

The strength route's rule for the particle it stores beside `gamma0` (`mc2`
and `charge`, the owner's answer 11 of 2026-12-08), ONE function for the thin
cavities (`_rf_stray_reference_message`) and the PTC cavities
(`_ptc_stray_reference_message`), so the compile and every override door judge
alike: `mc2` or `charge` without `gamma0` (read by nothing: a PTC cavity
without `gamma0` is the physical-input form, which takes the particle from the
reference in scope), and `charge` without `mc2` (no particle) are refused;
`nothing` otherwise. `stext` names the route's strength key(s) in the message.
"""
function _strength_route_particle_message(source::AbstractString, has, stext::AbstractString)
    held = [k for k in (:mc2, :charge) if has(k)]
    isempty(held) && return nothing
    has(:gamma0) || return "$(source): the element stores " * join(("`$k`" for k in held), " and ") *
        " on the strength route without `gamma0`; there mc2 and charge name the particle whose Lorentz factor " *
        "gamma0 is, so without gamma0 they would be read by nothing (a cavity storing no gamma0 takes its " *
        "particle from the reference in scope). Store gamma0 beside them ($(stext), gamma0, mc2, charge), or " *
        "drop them"
    has(:mc2) || return "$(source): the element stores `charge` on the strength route without `mc2`; a charge " *
        "names no particle without its rest energy, so the beam check could not read it. Store mc2 beside it " *
        "(one assignment at a time is judged as it lands, so assign `mc2` first, or give the keys together: " *
        "`with_overrides`, a snapshot's overrides), or drop it"
    return nothing
end
_stray_override_message(spec::Union{ElementSpec{:thin_rf_cavity},ElementSpec{:thin_accelerating_cavity}}, has) =
    _rf_stray_reference_message("ElementSpec{:$(kind(spec))}", has)

"""
    _reference_context(source; form = "`voltage` alone") -> ReferenceParticle

The reference the physical-input form compiles against: `_REFERENCE_CONTEXT[]`
(src/knowledge/Knowledge.jl), the executing beam's current reference under
`execute!(task, beam)` or the `reference` keyword of `compile_runtime`; refused
by name when none is in scope (a bare compile, or a beam built without one).
`form` names the spelling that took the form (the thin cavities' `voltage`
alone; the PTC finite-length cavities' omitted `gamma0`, plan step 5b).
"""
function _reference_context(source::AbstractString; form::AbstractString="`voltage` alone")
    ref = _REFERENCE_CONTEXT[]
    ref === nothing && throw(ArgumentError(
        "$(source): this cavity is the physical-input form ($(form)) and compiles against a \
         reference it does not declare, but no reference is in scope (a bare compile, or an executing \
         beam built with no reference). Compile it through a task with a beam that holds one, \
         execute!(task, beam) (the executing beam's current reference), or give the context, \
         compile_runtime(spec; reference = ReferenceParticle(; charge, mc2, E0 | p0c))"))
    return ref
end

# The "not given" marker of the cavity constructors' flat reference keywords
# (`gamma0`, `e0`, `mc2`, `charge`) and of the removed `beta0` is the one
# `_NOT_GIVEN` (`_NotGiven`, `_given`; src/knowledge/Knowledge.jl): PRESENCE is
# read, not value, so an explicit `nothing` meets the refusals a wrong number
# meets, never a silent default. (This file held its own copy, `_UNGIVEN`,
# until plan step 5b.)

"""
    _fold_reference(source, reference, voltage; gamma0, e0, mc2, charge)
        -> (gamma0, e0, mc2, charge)

The cavity constructors' reading of `reference` (design D12,
`docs/design/machine_description.md`): a `ReferenceParticle` stands in for the
flat reference keywords. With `reference = nothing` the flat keywords pass
through, `charge` defaulting to 1 as before; the flat keywords default to
`_NOT_GIVEN`, so presence is read, not value, and an explicit `nothing` (no
number) is refused by name on the pass-through rather than read as absent. With a
`ReferenceParticle`, the `strength` route gets its `gamma0` (the ONE reference
input of that route since owner decision 4, 2026-12-05; `beta0` is derived from
it at compile by the arithmetic the reference applied, so the compiled pair is
the reference's bit for bit) and its particle, `mc2` and `charge` (the owner's
answer 11 of 2026-12-08: stored beside `gamma0`, read by the beam check's
species half and by nothing that tracks), and the `voltage` route gets
`e0`, `mc2` and `charge` from its fields, the pair then derived by the same
`_reference_pair_fold` a flat call uses. Refused by name: any of `gamma0`,
`e0`, `mc2`, `charge` given beside `reference`, whatever its
value (the reference fixes them; a second spelling is a second place to be
wrong), and a `reference` that is not a `ReferenceParticle` (`beta0` is
refused before this, by `_refuse_removed_beta0`). The reference
object itself is not stored: on the voltage route its `E0`, `mc2` and `charge`
become the cavity's stored `e0`, `mc2` and `charge` (API migration stage 6, the
inputs the compile derives from), on the strength route the element keeps the
flat `gamma0`, `mc2` and `charge` a flat call with the reference's numbers
stores. On the pass-through, `e0` given without `voltage` is refused by name
(`_check_voltage_route_keywords`) rather than ignored, and so are `mc2` or
`charge` without `gamma0` and `charge` without `mc2`. `ReferenceParticle`
lives in `src/beam/reference.jl`, included after the elements, hence the `isa`
here rather than a dispatch.
"""
function _fold_reference(source::AbstractString, reference, voltage;
                         gamma0, e0, mc2, charge)
    if reference === nothing
        # A given value must be a number or a knob expression: an explicit
        # `nothing` (or anything else that is no number) is refused by name
        # here, where a wrong number meets its refusals below, never read as
        # "not given". Ungiven keywords pass on as `nothing`, the downstream
        # route checks' spelling of absence.
        for (name, value) in ((:gamma0, gamma0), (:e0, e0), (:mc2, mc2), (:charge, charge))
            _given(value) && !(value isa Number || value isa AbstractKnobExpression) &&
                throw(ArgumentError(
                    "$source: `$name` must be a number (or a knob expression); got \
                     $(repr(value)). Leave it out to take the default, or give \
                     `reference = ReferenceParticle(...)`"))
        end
        voltage === nothing && _check_voltage_route_keywords(source; e0, mc2, charge, gamma0)
        return (_given(gamma0) ? gamma0 : nothing),
               (_given(e0) ? e0 : nothing), (_given(mc2) ? mc2 : nothing),
               (_given(charge) ? charge : 1)
    end
    reference isa ReferenceParticle || throw(ArgumentError(
        "$source: `reference` must be a ReferenceParticle (ReferenceParticle(; charge, mc2, \
         E0 | p0c), design D12); got $(repr(reference))"))
    for (name, value) in ((:gamma0, gamma0), (:e0, e0), (:mc2, mc2), (:charge, charge))
        _given(value) && throw(ArgumentError(
            "$source: `$name` was given beside `reference`; the reference particle fixes \
             gamma0, e0, mc2 and charge, so drop `$name` and let `reference` supply \
             it, or drop `reference` and give the flat keywords"))
    end
    voltage === nothing || return nothing, reference.E0, reference.mc2, reference.charge
    # the strength route: the reference's gamma0 and, since the owner's answer 11 of 2026-12-08, its particle
    # (`mc2`, `charge`), stored beside gamma0 so the beam check's species half reaches the cavity
    return reference_gamma(reference), nothing, reference.mc2, reference.charge
end

"""
    _check_voltage_route_keywords(source; e0, mc2, charge, gamma0 = _NOT_GIVEN)

The strength route's reading of the voltage route's keywords (every cavity
kind that declares a reference, thin and PTC: `_fold_reference`,
`_ptc_cavity_reference`). `e0` is read only where `voltage` is given (`strength
= charge * voltage / (beta0 * e0)`, the pair from `e0` and `mc2`), so one given
without `voltage` is refused by name instead of being ignored: until 2026-11-25
a `ThinRFCavitySpec(f; strength, beta0, gamma0, e0 = ...)` built silently with
the `e0` unread (the R2 neighbour finding of the reference-particle batch); the
strength route's energy is `gamma0`, so an `e0` beside it is a second spelling
of one energy. `mc2` and `charge` beside `strength` and `gamma0` (the
stored form `reference` writes; the owner's answer 9 of 2026-12-08 at plan step 9's interview: legal, documented as the
stored form only) are the PARTICLE that `gamma0` is the Lorentz factor of (the owner's answer 11 of
2026-12-08, rounding-triage unit CP): stored as given (`charge` 1 when left
out, as on the voltage route) and read by the beam check's species half
(`_cavity_declared_species`, src/tasks/Tasks.jl), which a bare `gamma0` cannot
reach; `reference = ReferenceParticle(...)` stores the reference's own. Refused
by name: `mc2` or `charge` without `gamma0` (a PTC cavity's physical-input
form takes its particle from the reference in scope, so the value would be read
by nothing; a thin cavity needs `gamma0` beside `strength` anyway), and
`charge` without `mc2` (a charge names no particle without its rest energy). A
numeric `mc2` and `charge` are judged now by `ReferenceParticle`'s own rules
(`_check_strength_route_particle`), a knob expression where it resolves.
"""
function _check_voltage_route_keywords(source::AbstractString; e0, mc2, charge, gamma0=_NOT_GIVEN)
    _given(e0) && throw(ArgumentError(
        "$source: " * join(("`$n`" for (n, v) in ((:e0, e0), (:mc2, mc2), (:charge, charge)) if _given(v)), ", ") *
        " given without `voltage`; e0 is read on the voltage route only (strength = charge * voltage / \
         (beta0 * e0), beta0 and gamma0 from e0 and mc2) and would otherwise be ignored, the strength \
         route's energy being `gamma0`: give `voltage` with them, or drop `e0` and give `strength` with \
         `gamma0` (and, to name the particle, its `mc2` and `charge`); \
         `reference = ReferenceParticle(; charge, mc2, E0 | p0c)` is the spelling that carries \
         all of them"))
    (_given(mc2) || _given(charge)) || return nothing
    _given(gamma0) || throw(ArgumentError(
        "$source: " * join(("`$n`" for (n, v) in ((:mc2, mc2), (:charge, charge)) if _given(v)), " and ") *
        " given without `voltage` and without `gamma0`; on the strength route mc2 and charge name the \
         particle whose Lorentz factor `gamma0` is, so without `gamma0` they would be read by nothing (the \
         physical-input form takes its particle from the executing beam's reference): give `gamma0` with \
         them, or `reference = ReferenceParticle(; charge, mc2, E0 | p0c)`, or drop them"))
    _given(mc2) || throw(ArgumentError(
        "$source: `charge` given beside `strength` without `mc2`; a charge names no particle without its \
         rest energy, so the beam check could not read it: give `mc2` with it (the particle whose Lorentz \
         factor `gamma0` is), or `reference = ReferenceParticle(; charge, mc2, E0 | p0c)`, or drop `charge`"))
    _check_strength_route_particle(source, mc2, _given(charge) ? charge : 1)
    return nothing
end

"""
    _check_strength_route_particle(source, mc2, charge)

The eager value check of the particle a strength-route cavity stores beside
`gamma0` (`_check_voltage_route_keywords`): each a number or a knob
expression, and a number held to `ReferenceParticle`'s own rules, `charge`
finite and nonzero, `mc2` finite and positive, refused by name; a knob
expression is judged where it resolves (the beam check reads it resolved).
"""
function _check_strength_route_particle(source::AbstractString, mc2, charge)
    for (name, value) in ((:mc2, mc2), (:charge, charge))
        (value isa AbstractKnobExpression || (value isa Real && !(value isa Bool))) || throw(ArgumentError(
            "$source: `$name` must be a real number (or a knob expression); got $(repr(value))"))
    end
    charge isa AbstractKnobExpression || (isfinite(charge) && !iszero(charge)) || throw(ArgumentError(
        "$source: `charge` must be a finite, nonzero number of elementary charges (1 for a proton, -1 for \
         an electron), as ReferenceParticle requires; got $(repr(charge))"))
    mc2 isa AbstractKnobExpression || (isfinite(mc2) && mc2 > 0) || throw(ArgumentError(
        "$source: `mc2` must be a finite, positive rest energy in eV (PMASS_EV, EMASS_EV), as \
         ReferenceParticle requires; got $(repr(mc2))"))
    return nothing
end

# The particle a strength-route cavity stores beside `gamma0` (the owner's answer 11 of 2026-12-08): `mc2` and
# `charge` when `mc2` was given (by `reference = ...` or flat), nothing otherwise (a bare `gamma0` names no particle).
_strength_route_particle(mc2, charge) = mc2 === nothing ? (;) : (; mc2=mc2, charge=charge)

"""
    _cavity_reference_route(source, strength, gamma0, voltage, e0, mc2, charge)
        -> (strength, beta0, gamma0, inputs)

The two thin cavities' shared reading of their ONE reference input (owner
decision 4, 2026-12-05), after `_fold_reference`. The voltage route needs `e0`
and `mc2` (refused by name without them, and beside `strength` or `gamma0`):
it derives the pair and the strength once, to run the eager checks on them
(`_reference_pair_fold`, whose `gamma0 >= 1` refusal names `source`), and
returns its physical inputs as `inputs` (what the spec stores, stage 6). The
strength route needs `gamma0` (refused by name without it) and derives
`beta0` from it for the eager checks (`_beta_from_gamma_fold`, the same
refusal; an expression stays a tree, checked when it resolves at compile);
`inputs` is `nothing`. No pair check: the pair is derived, never typed.
"""
function _cavity_reference_route(source::AbstractString, strength, gamma0, voltage, e0, mc2, charge)
    if voltage !== nothing
        (e0 === nothing || mc2 === nothing) && throw(ArgumentError(
            "$(source) with `voltage` also needs `e0` and `mc2` (the reference energy), so the \
             dimensionless strength and the reference pair can be derived; or give `strength` with \
             `gamma0`, or `reference = ReferenceParticle(...)`"))
        strength === nothing || throw(ArgumentError(
            "give either `voltage` (with e0, mc2) or `strength`, not both"))
        gamma0 === nothing || throw(ArgumentError(
            "give either `voltage` (with e0, mc2 -- gamma0 and beta0 are derived from them) " *
            "or `strength` with `gamma0`, not a mix; " *
            "an explicit value here was previously overwritten silently"))
        beta0, g = _reference_pair_fold(e0, mc2; source=source)
        return _rf_strength_fold(voltage, e0, charge, beta0), beta0, g,
               (; voltage=voltage, e0=e0, mc2=mc2, charge=charge)
    end
    strength === nothing && throw(ArgumentError(
        "$(source) needs either `voltage` with `e0` and `mc2`, or `strength` \
         with `gamma0` (a `reference = ReferenceParticle(...)` stands in \
         for e0/mc2 or for gamma0)"))
    gamma0 === nothing && throw(ArgumentError(
        "$(source) needs `gamma0` beside `strength`: the reference Lorentz factor E0/mc2, from \
         which beta0 is derived at compile; or give `reference = ReferenceParticle(...)`"))
    return strength, _beta_from_gamma_fold(gamma0; source=source), gamma0, nothing
end

# The stored parameters of both forms: the strength derivation, the one
# reference input's refusals and the rule coercion, shared so the two forms
# cannot drift apart.
function _rf_cavity_params(frequency;
                      strength=nothing, beta0=_NOT_GIVEN, gamma0=_NOT_GIVEN,
                      voltage=nothing, e0=_NOT_GIVEN, mc2=_NOT_GIVEN, charge=_NOT_GIVEN,
                      reference=nothing,
                      phase=0, L=0, phase_noise=nothing, strength_noise=nothing,
                      tracking_method=Symplectic6DMap(), kwargs...)
    # The removed spellings first, before anything is derived or built (owner
    # decisions 4 and 6, 2026-12-05): `beta0` is no input on any route.
    _refuse_removed_beta0("ThinRFCavitySpec", beta0, gamma0, voltage, reference)
    # `reference = ReferenceParticle(...)` stands in for the flat reference
    # keywords (design D12): a flat keyword given beside it is refused by name,
    # and `charge` takes its default of 1 here, once the fold has seen whether
    # it was given (`_fold_reference`).
    # The physical-input form (stage 6, ruling 42): the voltage stored, the
    # reference the executing beam's at compile; nothing to derive or check
    # here beyond the frequency.
    if _rf_physical_input_form("ThinRFCavitySpec", voltage, reference;
                               strength, gamma0, e0, mc2, charge)
        frequency isa AbstractKnobExpression ||
            frequency > 0 || throw(ArgumentError("frequency must be positive, got $frequency"))
        T = _cavity_eltype(voltage, frequency, phase, L)
        return (; frequency=_as_number_or_expression(T, frequency), voltage=voltage,
                  phase=_as_number_or_expression(T, phase), L=_as_number_or_expression(T, L),
                  phase_noise=_rule_scalar(phase_noise, :phase_noise),
                  strength_noise=_rule_scalar(strength_noise, :strength_noise),
                  tracking_method=tracking_method, kwargs...)
    end
    gamma0, e0, mc2, charge = _fold_reference("ThinRFCavitySpec", reference, voltage;
                                              gamma0, e0, mc2, charge)
    strength, beta0, gamma0, inputs = _cavity_reference_route("ThinRFCavitySpec", strength, gamma0,
                                                             voltage, e0, mc2, charge)
    # The eager checks run on numbers; a knob expression resolves at compile
    # (design D10; the docstring names what the compile re-checks).
    frequency isa AbstractKnobExpression ||
        frequency > 0 || throw(ArgumentError("frequency must be positive, got $frequency"))
    # The storage type: the derived triple with the frequency, phase and `L`
    # (an expression left out). The strength route stores `strength` and
    # `gamma0` in it (`beta0` is derived at compile); the voltage route stores
    # its inputs as given (stage 6).
    T = _cavity_eltype(strength, frequency, phase, L, beta0, gamma0)
    normalized = inputs === nothing ?
        (; strength=_as_number_or_expression(T, strength), gamma0=_stored_reference_input(T, gamma0),
           _strength_route_particle(mc2, charge)...) :
        inputs
    # The two rule parameters are stored coerced, as the crab cavity stores
    # its tuples: `nothing` when inactive, so `params(spec)` lists them and a
    # keyword rebuild round-trips; the harmon keyword form builds through this
    # method and inherits them.
    return (; frequency=_as_number_or_expression(T, frequency), normalized...,
              phase=_as_number_or_expression(T, phase), L=_as_number_or_expression(T, L),
              phase_noise=_rule_scalar(phase_noise, :phase_noise),
              strength_noise=_rule_scalar(strength_noise, :strength_noise),
              tracking_method=tracking_method, kwargs...)
end

"""
    ThinRFCavitySpec(; frequency, ...)
    ThinRFCavitySpec(; harmon, ...)

Keyword form. Same element; exists because reflection builds every kind by
keyword alone, and because a spec rebuilt from `parameter_schema` should round
trip.

`harmon` is the alternative to `frequency`: the harmonic number `h`, with
`f = h·β₀c/C` resolved against the line's circumference **when a task
compiles the line** (the survey channel already walks the total arc — the
theory note's "the line knows C"). A harmon cavity compiled bare has no
circumference to resolve against and throws at its first kick rather than
guessing (§9 item 3's answer). Exactly one of `frequency`/`harmon` may be
given.
"""
function ThinRFCavitySpec(; frequency=nothing, harmon=nothing, kwargs...)
    if harmon !== nothing
        frequency === nothing || throw(ArgumentError(_RF_FREQUENCY_OR_HARMON))
        harmon isa AbstractKnobExpression && throw(ArgumentError(
            "ThinRFCavitySpec: harmon cannot be a knob expression (it is resolved against the line's " *
            "circumference at task compile); put the knob on frequency instead, " *
            "frequency=@knob_expr(...), or give harmon from knob_value(expression)"))
        harmon > 0 || throw(ArgumentError("harmon must be positive, got $harmon"))
        # The frequency checks are deferred to the bind; everything else --
        # strength derivation, the one reference input's refusals -- is shared by
        # constructing at a positive placeholder frequency and swapping the
        # stored parameters, so the two forms cannot drift apart.
        spec = ThinRFCavitySpec(1.0; kwargs...)
        p = getfield(spec, :params)
        delete!(p, :frequency)
        p[:harmon] = harmon
        return spec
    end
    frequency === nothing && throw(ArgumentError(
        "ThinRFCavitySpec needs `frequency` (Hz) or `harmon`"))
    return ThinRFCavitySpec(frequency; kwargs...)
end

# The frequency/harmon exclusivity, one sentence for the keyword form above and
# the positional route (stage 1 of docs/design/api_reference_and_task_interfaces.md:
# until then `ThinRFCavitySpec(f; harmon = h)` stored both and compiled).
const _RF_FREQUENCY_OR_HARMON = "give either `frequency` (Hz) or `harmon` (harmonic number, " *
    "resolved against the line's circumference at task compile), not both"
function _refuse_rf_harmon_beside_frequency(who::AbstractString, kwargs)
    get(kwargs, :harmon, nothing) === nothing || throw(ArgumentError("$(who): " * _RF_FREQUENCY_OR_HARMON))
    return nothing
end

# The typed keyword form, `ThinRFCavitySpec{T}(; frequency, ...)` or
# `{T}(; harmon, ...)`: the keyword route above with `numeric_type = T`. An
# unequal `numeric_type` keyword beside `T` is refused by name (stage 1); until
# then this forward let the keyword win, while every other kind's typed form
# kept `T`.
function (::Type{ThinRFCavitySpec{T}})(; kwargs...) where {T}
    _refuse_numeric_type_conflict(T, get(kwargs, :numeric_type, nothing))
    return ThinRFCavitySpec(; kwargs..., numeric_type=T)
end

# A mismatched beam is refused at compile by name (`_required_beam_eltype`,
# src/track/Track.jl, derived from the `T` parameter below; the check in
# src/tasks/Tasks.jl). This kernel is one of the measured device failures:
# `_rf_kick` returns the input tuple (its `z` slip-shifted when surveyed)
# from `iszero(strength)` and the converted pair from its kick, so a Float32
# beam through a Float64 cavity returns tuples of two types and `fusedTrack`
# does not compile as device IR, where the CPU narrowed every coordinate on
# store without a word (2026-10-16 neighbour audit, S2-2). The remedy is the
# registry-derived one:
# `ThinRFCavitySpec{Float32}(; ...)` or the beam in the cavity's type.
#
# `T = numeric_type(spec)`, the one rule of every kind: the stored type of a
# `ThinRFCavitySpec{T}` (fix H, 2026-10-16), else the promotion of every
# numeric parameter over a FLOOR of Float64 (src/knowledge/Knowledge.jl), so
# Float32 parameters of the untyped form -- it stores them when every input is
# Float32 -- compile to a Float64 cavity, a dual or complex parameter to its
# type, and nothing is ever narrowed.
function ThinRFCavity(spec::ElementSpec{:thin_rf_cavity},
                  method::AbstractTrackingMethod=tracking_method(spec))
    T = numeric_type(spec)
    f = getparam(spec, :frequency, nothing)
    # The normalized triple: `strength` and `gamma0` stored by the strength
    # route, derived from the stored physical inputs by the voltage route
    # (stage 6), `beta0` derived from `gamma0` on both (owner decision 4,
    # 2026-12-05; `_rf_normalized`). The compiled cavity keeps both.
    s_derived, b_derived, g_derived = _rf_normalized("ThinRFCavitySpec", spec)
    beta0 = T(b_derived)
    gamma0 = T(g_derived)
    # A harmon cavity has no frequency until a line's circumference resolves
    # it: k stays NaN out of a bare compile, `_bind_survey` fills it, and the
    # kick refuses to run on NaN rather than track garbage (Sec. 9 item 3).
    _check_cavity_at_compile("ThinRFCavitySpec", f === nothing ? nothing : T(f), gamma0)
    k = f === nothing ? T(NaN) : T(2) * T(pi) * T(f) / T(CLIGHT)
    return ThinRFCavity{typeof(method),T}(
        method, T(s_derived), k, T(getparam(spec, :phase, 0)),
        T(getparam(spec, :L, 0)), beta0, gamma0,
        T(NaN))
end

"""
    _check_cavity_at_compile(source, frequency, gamma0)

The value checks of the cavity construction paths, re-run on the values the
compile reads. The friendly constructors check the NUMBERS they are given (a
positive frequency, `gamma0 >= 1` through `_beta_from_gamma`); a knob
expression resolves only at compile (design D10), and the flexible form
`ElementSpec{kind}(; ...)` checks nothing, so this is the one site both routes
pass (stage 2 review of unit C, findings 3 and 4: a knob frequency of -1
compiled and tracked). `frequency` is `nothing` for a harmon cavity, bound
later. The reference keeps ONE check, `gamma0 >= 1` on the value in the
cavity's type (owner decision 4, 2026-12-05): `beta0` is derived from `gamma0`
(`_rf_normalized`), which refused a value below 1 by name before the
conversion, so the pair is consistent to the rounding of its derivation and
the pair-consistency check this function ran until then (with a rounding
allowance per stored precision, `_rf_stored_unit`) went with the spelling that
could type an inconsistent pair. The refusals name the parameter and quote the
resolved values.
"""
function _check_cavity_at_compile(source::AbstractString, frequency, gamma0)
    frequency === nothing || (isfinite(frequency) && real(frequency) > 0) || throw(ArgumentError(
        "$(source): frequency must be positive and finite, got $(frequency) (the value at compile; a knob " *
        "frequency resolves here, the flexible form is checked only here)"))
    real(gamma0) >= 1 || throw(ArgumentError(
        "$(source): gamma0 = $(gamma0) is below 1 (the value at compile). The reference gamma is E0/mc2 " *
        "with E0 the TOTAL energy, not the kinetic energy"))
    _beta_from_gamma(gamma0; source=source)     # at rest or non-finite: refused by name (lead R2-3)
    return nothing
end

"""
    _attach_survey(elem::ThinRFCavity, ds_turn)

Rebuild the runtime cavity with its survey value bound. Called by
`_bind_survey` (Tasks.jl) when a task compiles a line containing this cavity;
never by users. Rebuilding rather than mutating keeps the compiled op
immutable and `isbits`, which the CUDA kernels require.
"""
_attach_survey(elem::ThinRFCavity{M,T}, ds_turn::Real,
               k::Real=elem.k) where {M,T} =
    ThinRFCavity{M,T}(elem.method, elem.strength, T(k), elem.phase, elem.L,
                      elem.beta0, elem.gamma0, T(ds_turn))

_has_survey(elem::ThinRFCavity) = !isnan(elem.ds_turn)

# Defined here, above the `@element_spec` block, for the same reason the crab
# cavity's `_rule_tuple` is: the block constructs the example at include time
# through the friendly constructor, which calls this.
"""
    _rule_scalar(value, parameter::Symbol)

Coerce a `phase_noise` / `strength_noise` keyword of the RF cavity to its one
rule: `nothing` (inactive, the default) or a concrete `AbstractTurnRule`
(`WhiteNoise`, `PinkNoise`, `TurnTable`, `SpectralNoise`; the messages name the catalogue
through `_turn_rule_names()`), returned as given. The RF cavity's phase and
strength are SCALARS, so a tuple or vector -- the crab cavity's per-harmonic
shape -- is refused by name rather than unwrapped, and any other value is
refused as not a rule. Called by the friendly constructor and again by
`_turn_modulation_wrap` and `_turn_rule_values`, so a raw
`ElementSpec{:thin_rf_cavity}(; ...)` carrying an uncoerced value is checked
at compile. The rule test is the crab cavity's body-level `_is_turn_rule`
(`src/elements/crab_cavity.jl`): this file too is included before
`turn_modulated.jl` defines the rule root.
"""
function _rule_scalar(value, parameter::Symbol)
    value isa Union{Tuple,AbstractVector} && throw(ArgumentError(
        "the RF cavity's phase and strength are scalars: give one rule or nothing " *
        "for $(parameter), not a tuple ($(_turn_rule_names())); got a $(typeof(value))"))
    _is_turn_rule(value) || throw(ArgumentError(
        "$(parameter) must be nothing or a rule ($(_turn_rule_names())); " *
        "got a $(typeof(value))"))
    return value
end

@element_spec begin
    kind = :thin_rf_cavity
    spec_type = ElementSpec{:thin_rf_cavity}
    friendly_constructor = ThinRFCavitySpec
    runtime_type = ThinRFCavity
    description = "Thin RF cavity without acceleration: one localised longitudinal kick between two half drifts."
    keywords = [:harmonic, :thick_element, :turn_modulation]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        frequency=ParamMeta(type=Union{Nothing,Real}, default=nothing, unit="Hz", meaning="RF frequency, in Hz as ThinCrabCavity takes it and not MAD-X's MHz. Give frequency OR harmon; a harmon spec stores no frequency at all"),
        harmon=ParamMeta(type=Union{Nothing,Integer}, default=nothing, meaning="harmonic number h, the alternative to frequency: f = h*beta0*c/C is resolved against the line's total arc length when a task compiles the line (the survey channel). A harmon cavity compiled bare throws at its first kick rather than guess a circumference"),
        strength=ParamMeta(type=Union{Nothing,Real}, default=nothing, meaning="dimensionless kick qV/(P0 c): the change in p_t per unit sin. The STRENGTH route stores it with gamma0 (a fixed input, kept as given); the VOLTAGE route stores voltage, e0, mc2 and charge instead and derives it at compile (API migration stage 6), so no absolute energy is stored on the element as a second copy of the reference energy (the beam's reference.E0)"),
        phase=ParamMeta(type=Real, default=0, unit="rad", meaning="RF phase in radians, entering as the additive `k*z1 + phase` with z1 the TIME_ENERGY coordinate (z/beta in the tracked convention; coincides with ThinCrabCavity's k*z only at beta = 1). phase = 0 gives no net acceleration, which is a ring's natural zero; an accelerating cavity is a different element with a different zero"),
        gamma0=ParamMeta(type=Union{Nothing,Real}, default=nothing, meaning="reference Lorentz factor E0/mc2, dimensionless: the strength route's ONE reference input (owner decision 4, 2026-12-05), stored as given and at least 1 (refused by name below 1, at construction for a number and at compile for a knob expression); absent on the voltage route, which derives it at compile from e0/mc2. The reference velocity beta0 = sqrt((gamma0 - 1)(gamma0 + 1))/gamma0 is DERIVED from it at compile and kept on the compiled cavity beside it: the pair fixes the exact conversion between longitudinal conventions and the energy-to-momentum factor. beta0 is no parameter: a beta0 keyword, assignment, placement override or snapshot key is refused by name with this replacement (removed in the API cleanup, owner decision 6). " * _REFERENCE_KEY_NOTHING_RULE),
        voltage=ParamMeta(type=Union{Nothing,Real}, default=nothing, unit="V", meaning="peak voltage in volts, the voltage route's physical input, stored as given (API migration stage 6) with e0, mc2 and charge, from which the compile derives strength = charge*voltage/(beta0*e0) and the pair, bit for bit the strength-built element's. Alone, with none of e0, mc2, charge, gamma0 or reference, it is the PHYSICAL-INPUT form, whose reference is the executing beam's current reference (execute!(task, beam)) or the compile context compile_runtime(spec; reference = ...), refused by name without either; a number or a knob expression"),
        e0=ParamMeta(type=Union{Nothing,Real}, default=nothing, unit="eV", meaning="the voltage route's reference TOTAL energy in eV (reference = ReferenceParticle(...) stores its E0 here, a knob-built reference its expression), stored as given; absent on the strength route and on the physical-input form. " * _REFERENCE_KEY_NOTHING_RULE),
        mc2=ParamMeta(type=Union{Nothing,Real}, default=nothing, unit="eV", meaning="the reference particle's rest energy in eV (PMASS_EV, EMASS_EV, or the reference's mc2), stored as given: on the voltage route an input of the derived strength and pair; on the strength route, beside gamma0, the particle gamma0 names (reference = ReferenceParticle(...) stores it; given directly beside strength and gamma0 it is read as that stored form, the form a snapshot or the class form hands back, documented as the stored form only; the owner's answers 11 and 9 of 2026-12-08), read by no number of the map and by the beam check, which holds the cavity to the executing beam's species; absent on a strength route given a bare gamma0 (no species check: an energy names no particle) and on the physical-input form. " * _REFERENCE_KEY_NOTHING_RULE),
        charge=ParamMeta(type=Union{Nothing,Real}, default=nothing, meaning="the reference particle's charge in units of the elementary charge, signed, stored as given (1 when the flat keywords leave it out; the reference's charge with reference = ...): on the voltage route an input of the derived strength; on the strength route, with mc2 beside gamma0, the particle's charge, read by the beam check's species half only (the owner's answer 11 of 2026-12-08; refused without mc2); absent on a strength route given a bare gamma0, and on the physical-input form, which takes it from the reference in scope. " * _REFERENCE_KEY_NOTHING_RULE),
        L=ParamMeta(type=Real, default=0, unit="m", meaning="cavity length, which buys DRIFT SPACE only: the kick stays a single localised impulse at the centre, as AT's CavityPass does, so a lattice gets the right arc positions without the element pretending to integrate the field. L = 0 is the exact limit of that rather than a separate model. No transit-time factor and no RF focusing; the velocity slip is the survey channel's (ds_turn, bound when a task compiles the line and applied whatever the voltage), not L's -- see the element docstring"),
        phase_noise=ParamMeta(type=Union{Nothing,AbstractTurnRule}, unit="rad", default=nothing, meaning="turn-by-turn additive phase modulation: nothing (inactive) or ONE rule (WhiteNoise, PinkNoise, TurnTable, SpectralNoise -- the last resolving to a TurnTable at compile_runtime) realised once per turn on the host by the TurnModulated wrap at compile_runtime, never read by the kernel; the phase is a scalar, so a tuple is refused; see src/elements/turn_modulated.jl"),
        strength_noise=ParamMeta(type=Union{Nothing,AbstractTurnRule}, default=nothing, meaning="turn-by-turn RELATIVE modulation of the strength qV/(P0 c), dimensionless: nothing (inactive) or ONE rule (WhiteNoise, PinkNoise, TurnTable, SpectralNoise -- the last resolving to a TurnTable at compile_runtime), the strength being a scalar, whose realised per-turn value d scales the strength to strength (1 + d) -- one voltage driver (relative, 2026-10-15); a WhiteNoise sigma is the relative voltage jitter's rms itself and a TurnTable holds relative factors"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,
    )
    example = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV)
    construction_help = "Friendly constructor: ThinRFCavitySpec(frequency; voltage, e0, mc2, charge=1, phase=0, L=0) or ThinRFCavitySpec(frequency; strength, gamma0, phase=0, L=0, tracking_method=Symplectic6DMap()), or either with reference = ReferenceParticle(; charge, mc2, E0 | p0c) in place of the flat reference keywords (design D12: gamma0 beside strength, e0/mc2/charge beside voltage). ONE reference input (owner decision 4, 2026-12-05): gamma0, or the energy, never beta0, which the compile derives as sqrt((gamma0 - 1)(gamma0 + 1))/gamma0 and the compiled cavity keeps beside gamma0; the beta0 plus gamma0 spelling and beta0 alone are refused by name with the replacement (removed in the API cleanup, owner decision 6), on the constructor, the flexible form, an assignment or placement override and the snapshot reader alike, and the one value check on the reference is that it moves: gamma0 finite and above 1 (a reference at rest or a non-finite one refused by name, as ReferenceParticle refuses it; a knob-given energy or gamma0 checked when it resolves, at compile). The voltage route stores voltage, e0, mc2 and charge as given (the reference's E0, mc2 and charge with reference = ...) and the compile derives strength, beta0 and gamma0 from them by the construction fold's arithmetic, bit for bit the strength-built element's (API migration stage 6; an untyped all-Float32 flat call derives in Float32 and compiles in Float64), the strength route stores strength and gamma0, and with reference = ... also the reference's particle, mc2 and charge, beside gamma0 (the stored form, which a snapshot or the class form reads back, documented as the stored form only; the owner's answers 11 and 9 of 2026-12-08), read by no number of the map and by the beam check, which holds a cavity declaring a particle to the executing beam's species, a bare gamma0 to its Lorentz factor only; the reference object itself is not stored; a flat reference keyword given beside reference is refused by name, as is a reference that is not a ReferenceParticle; e0 is read on the voltage route only, and one given without voltage is refused by name rather than ignored, as are mc2 or charge without gamma0 and charge without mc2; voltage ALONE (no e0, mc2, charge, gamma0, reference) is the PHYSICAL-INPUT form, whose reference is the executing beam's current reference under execute!(task, beam) or the compile context compile_runtime(spec; reference = ReferenceParticle(...)), refused by name without either, a cavity declaring its own reference refusing that keyword and charge beside the bare voltage refused by name; keyword-only alternative ThinRFCavitySpec(harmon=h; ...) stores the harmonic number instead of a frequency -- f = h*beta0*c/C resolves against the line's total arc length when a task compiles the line, and a harmon cavity compiled bare throws at its first kick rather than guess a circumference (give exactly one of frequency/harmon). Turn-by-turn modulation: phase_noise and strength_noise are each nothing (inactive, the default) or ONE rule, WhiteNoise(sigma; rng_id), PinkNoise(sigma; rng_id, octaves), TurnTable(offsets; name) or SpectralNoise(sigma, band, spectrum; rng_id, turns), which resolves to a TurnTable when the line compiles -- the phase and the strength are scalars, so a tuple is refused -- whose realised per-turn value (an offset in rad added to the phase for phase_noise; for strength_noise a dimensionless relative factor d scaling the strength to strength (1 + d), one voltage driver, so a relative voltage jitter's rms is the rule's sigma itself and a table holds relative factors -- relative, 2026-10-15) is applied once per turn by the TurnModulated wrap that compile_runtime builds, never by the kernel; the survey binding (ds_turn, a harmon cavity's k) is carried into every realised cavity. Numeric type: the compiled cavity is numeric_type(spec), the promotion of the parameters over a Float64 floor for the untyped form, so Float32 inputs compile to a Float64 cavity and nothing is narrowed; ThinRFCavitySpec{Float32}(frequency; ...) is the typed form (numeric_type = Float32 stored), the Float32 cavity, where a Float64 turn table is refused rather than promoted. A THIN RF cavity WITHOUT acceleration -- Bmad's rfcavity, not its lcavity -- so the reference energy is constant through it and phase = 0 is no net acceleration. Thin means ONE localised kick: L buys drift space so the cavity occupies its proper arc length, but there is no transit-time factor and no RF focusing, the same standing as ThinCrabCavity and ThinMultipole. THIRD model boundary, CONDITIONAL since the F16 closure (2026-08-14): a cavity compiled BARE -- outside a task line -- has no velocity-slip term, so a ring it closes has slip factor alpha_c alone, missing -1/gamma0^2 (the recorded 1.84x synchrotron-tune error at a 2.5 GeV proton with alpha_c = 0.2, and the wrong side of transition whenever alpha_c < 1/gamma0^2). A cavity compiled THROUGH A TASK LINE is bound to the geometric survey and applies the exact velocity slip as a symplectic z-shift ds_turn*(beta/beta0 - 1) before its kick, closing the ring with the full eta = alpha_c - 1/gamma0^2 on every path and backend -- whatever the voltage, so a survey-bound cavity at zero voltage is its slip share alone and only a BARE cavity at zero voltage is exactly the identity (F-91, 2026-10-19); a cavity inside a kept-whole own-state sub-line is surveyed through the line and bound like one at task level (since 2026-10-18; before that it was refused loudly at compile). Physics: docs/theory/arc_survey_and_velocity_slip.md. Frequency in Hz and phase in radians, matching ThinCrabCavity so that `phase` means one thing across every RF element. The voltage route stores the energy it was given and the compile reduces it to a dimensionless strength, so the compiled element carries ratios only and nothing on it can disagree with the reference energy (the beam's reference.E0; a design reference is the machine's saved data). The body is written in the TIME_ENERGY convention and conjugated back by convert_longitudinal, which is why there is no beta factor in it. Design: docs/theory/rf_cavity_and_reference_energy.md. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form ThinRFCavitySpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

# ---------------------------------------------------------------------------
# Turn-by-turn modulation of the thin RF cavity: phase and strength noise by
# the same wrap as the crab cavity's (docs/design/turn_modulation.md, section
# 9 item 3: a second element kind proves the wrapper element-agnostic before
# any generalisation of the rule set). The generic machinery -- the rules, the
# wrapper, the pure hook, the slot protocol and the walks over it -- lives in
# `src/elements/turn_modulated.jl`; this block is the RF cavity's side of the
# seam: one scalar slot per parameter (phase slot 1, strength slot 2), the
# container, its `realize`, the compile-time wrap and the two protocol
# methods. Survey: `_survey_rebind(::TurnModulated)` (Tasks.jl) binds the
# NOMINAL cavity once, so a task-compiled wrapper carries a survey-bound `base`
# (a finite `k` for a harmon cavity, `ds_turn` the arc from the previous kick)
# and `realize` carries both into every realised cavity verbatim.
# ---------------------------------------------------------------------------

"""
    RFCavityNoise(phase, strength)

The rule container `TurnModulated` carries for a `ThinRFCavity`: one entry for
the phase (`phase_noise`, an offset in rad, slot 1) and one for the strength
(`strength_noise`, a dimensionless relative factor `d` realised as
`strength (1 + d)`, slot 2; relative, 2026-10-15), each `nothing` (inactive)
or a rule (`WhiteNoise`, `PinkNoise`,
`TurnTable`). Two scalars, no tuple: the RF cavity has one phase and one
strength, which is why `_rule_scalar` refuses a tuple where the crab cavity's
`_rule_tuple` requires one.
"""
struct RFCavityNoise{P,S}
    phase::P
    strength::S
end

"""
    _realize_draws(rules::RFCavityNoise, base::ThinRFCavity{M,T}, ctx) -> (cavity, rules′, draws)
    realize(rules::RFCavityNoise, base::ThinRFCavity{M,T}, ctx) -> (cavity, rules′)

The cavity to track on turn `ctx.turn`: `base` with the realised phase offset
(slot 1) added to `phase` and the realised strength factor `d` (slot 2)
scaling `strength` to `strength (1 + d)` (relative, 2026-10-15; an inactive
slot's `d` is zero and leaves the strength bitwise unchanged), together with
the rules' successors and, from `_realize_draws`, the two draws `(dphase,
dstrength)` the cavity was built from (`docs/design/turn_modulation_record.md`,
D5); `realize` is the two-element projection. EVERY other field is carried
verbatim -- `method`, `k`, `L`, `beta0`, `gamma0` and the survey channel
`ds_turn` -- so a survey-bound base realises survey-bound cavities, and a
harmon cavity realised before binding keeps `k = NaN` and refuses to kick
exactly as its nominal does. Same type in and out, no allocation; the
successor container has the type of `rules` because every shipped rule is
stateless.
"""
function _realize_draws(rules::RFCavityNoise, base::ThinRFCavity{M,T}, ctx::TrackingContext) where {M,T}
    dphase, phase_rule = _turn_offset(rules.phase, ctx, 1, T)
    dstrength, strength_rule = _turn_offset(rules.strength, ctx, 2, T)
    realised = ThinRFCavity{M,T}(base.method, base.strength * (one(T) + dstrength), base.k,
                                 base.phase + dphase, base.L, base.beta0, base.gamma0,
                                 base.ds_turn)
    return realised, RFCavityNoise(phase_rule, strength_rule), (dphase, dstrength)
end

function realize(rules::RFCavityNoise, base::ThinRFCavity, ctx::TrackingContext)
    realised, successor, _ = _realize_draws(rules, base, ctx)
    return realised, successor
end

"""
    _turn_modulation_wrap(spec::ElementSpec{:thin_rf_cavity}, inner::ThinRFCavity)

The RF cavity's method of the compile-time wrap: `inner` itself when both
`phase_noise` and `strength_noise` are `nothing`, otherwise
`TurnModulated(inner, RFCavityNoise(phase_rule, strength_rule))`. Both
parameters pass through `_rule_scalar` here as well, so a raw spec is checked,
and through `_resolve_turn_rule` with their slots (phase 1, strength 2), which
turns a `SpectralNoise` into its `TurnTable{T}` under the global seed in
force, its claimed `rng_id` and that slot.
A rule bound to a numeric type (`_rule_numeric_type`, a `TurnTable{T′}`) other
than the cavity's `T` is refused with an `ArgumentError` rather than promoted.
`T` is `numeric_type(spec)`: `Float64` for every real parameter precision of
the untyped form (the floor) and the stored type of `ThinRFCavitySpec{T}`, so
a `Float32` table on the `Float64` cavity and a `Float64` table on a `Float32`
or dual-typed one are all refused the same way, as on the crab twin (fix D and
fix H, 2026-10-16).
`inner` is the NOMINAL cavity, unbound at this point (`k` is NaN for a harmon
spec and `ds_turn` is NaN for every spec; a task binds them on the wrapper's
`base` afterwards), and the rule's realised value is applied at run time on
top of it (added to the phase, scaling the strength as `strength (1 + d)`).
"""
function _turn_modulation_wrap(spec::ElementSpec{:thin_rf_cavity}, inner::ThinRFCavity{M,T}) where {M,T}
    # Resolution as on the crab cavity: a `SpectralNoise` becomes its `TurnTable{T}`
    # here (`_resolve_turn_rule`, src/elements/turn_modulated.jl), under the
    # slot it realises on -- the phase is slot 1, the strength slot 2, the
    # numbering of `_slot_rules` -- so the two slots sharing one rng_id hold
    # independent tables (review F1, 2026-10-16).
    phase_rule = _resolve_turn_rule(_rule_scalar(getparam(spec, :phase_noise, nothing), :phase_noise), 1, T)
    strength_rule = _resolve_turn_rule(
        _rule_scalar(getparam(spec, :strength_noise, nothing), :strength_noise), 2, T)
    (phase_rule === nothing && strength_rule === nothing) && return inner
    _check_rule_numeric_type(phase_rule, :phase_noise, T)
    _check_rule_numeric_type(strength_rule, :strength_noise, T)
    return TurnModulated(inner, RFCavityNoise(phase_rule, strength_rule))
end

# The scalar twin of the crab cavity's `_check_rule_numeric_types`: the
# message names the parameter without an index, since the slot IS the
# parameter. `T` is Float64 for every RF cavity the untyped form builds from
# real parameters (`numeric_type`'s floor) and the stored type of a
# `ThinRFCavitySpec{T}`, so both readings of the message are reachable (a
# Float64 table on a Float32 cavity since fix H, 2026-10-16); an owner item in
# docs/todo.md decides tables on dual-typed cavities.
function _check_rule_numeric_type(rule, parameter::Symbol, ::Type{T}) where {T}
    bound = _rule_numeric_type(rule)
    (bound === nothing || bound === T) || throw(ArgumentError(
        "$(parameter): a $(bound) turn table on a $(T) cavity is refused " *
        "rather than promoted; convert the table to $(T)"))
    return nothing
end

"""
    _slot_rules(rules::RFCavityNoise) -> Tuple

The container's two slots in slot order, `("phase_noise", rules.phase)` then
`("strength_noise", rules.strength)` -- bare parameter names, no index, since
each parameter IS its slot. The slot protocol of
`src/elements/turn_modulated.jl` builds the window check ("ThinRFCavity
phase_noise" in its message) and the provenance slots from this declaration.
"""
_slot_rules(rules::RFCavityNoise) =
    (("phase_noise", rules.phase), ("strength_noise", rules.strength))

"""
    _slot_nominals(rules::RFCavityNoise, base::ThinRFCavity) -> Tuple

The two slots' nominal parameters in the order of `_slot_rules`: `(phase =
base.phase, strength = base.strength)` for the phase slot and again for the
strength slot -- the realised phase is `phase + d`, the realised strength
`strength (1 + d)`. Written by the run artifact as `nominal_phase` and
`nominal_strength` on each active slot's provenance group
(`docs/design/turn_modulation_record.md`, D3 and D7). `strength` is the
compiled `qV/(P0 c)` the kick uses, not the voltage.
"""
_slot_nominals(rules::RFCavityNoise, base::ThinRFCavity) =
    ((phase = base.phase, strength = base.strength),
     (phase = base.phase, strength = base.strength))

"""
    _turn_rule_values(spec::ElementSpec{:thin_rf_cavity}) -> Vector{Any}

The spec's two rule objects, `phase_noise` then `strength_noise` (`nothing`
where inactive), each passed through `_rule_scalar` so a malformed raw spec
fails here as it would at compile; the generic `_collect_turn_modulation_ids!`
draws the distinct stream ids from them.
"""
_turn_rule_values(spec::ElementSpec{:thin_rf_cavity}) =
    Any[_rule_scalar(getparam(spec, :phase_noise, nothing), :phase_noise),
        _rule_scalar(getparam(spec, :strength_noise, nothing), :strength_noise)]

# ---------------------------------------------------------------------------
# The ring cavity's REFERENCE DEPENDENCE (API migration stage 6, rulings 36
# and 37 of docs/design/api_reference_and_task_interfaces.md): the payload a
# `ReferenceRamp`'s prepared route binds on the cavity's `TurnModulated`
# wrapper (`_bind_reference_dependence`, src/tasks/Tasks.jl) and the
# per-turn nominal `_prepare` derives from it at the window's live reference.
# The payload holds the PHYSICAL INPUTS the voltage route stores (`voltage`,
# `charge`, `mc2`, as given, in their own types), the harmonic number and the
# circumference the survey bound the cavity against, and -- for a phase bound
# to a companion knob of the ramp -- the companion's program; the nominal of
# turn `n` is then `_rf_normalized`'s own derivation at `E0(n)` and the
# survey's own rebind of `k`, so it is bit for bit the cavity the recompile
# route compiles once the knob holds `E0(n)` (the suite pins the identity per
# turn and the two routes' coordinates). Nothing is ever rescaled from the
# previous turn's nominal.
# ---------------------------------------------------------------------------

"""
    _PhaseProgram(values, start_turn)

The deterministic program of a cavity phase bound to a `ReferenceRamp`
companion knob (`phase = @knob_expr(rf.phi_s)` with `rf.phi_s` among the
ramp's `companions`): the companion's values with the ramp's `start_turn`,
read per turn with the ramp's own index rule (the first value before
`start_turn`, the last after the program ends) -- the value the knob holds on
that turn under the recompile route. Host data, so a wrapper carrying it is
not `isbits`, as one carrying a `TurnTable` is not.
"""
struct _PhaseProgram
    values::Vector{Float64}
    start_turn::Int64
end
@inline _program_value(p::_PhaseProgram, turn) =
    @inbounds p.values[clamp(Int(turn) - Int(p.start_turn) + 1, 1, length(p.values))]

"""
    RFReferenceDependence{V,Q,C,P}

The reference dependence of a `ThinRFCavity` (see the block comment above):
`voltage`, `charge` and `mc2` as the spec stores them (the physical-input form
takes `charge` and `mc2` from the ramp's reference, whose species the
entrance check equates with the executing beam's), `harmon` (`0.0` for a
frequency cavity, whose `k` is carried verbatim), `circumference` (the arc
length the survey resolved the harmon cavity against) and `phase_program`
(`nothing`, or the `_PhaseProgram` of a companion-bound phase). `isbits` when
`P === Nothing`.
"""
struct RFReferenceDependence{V,Q,C,P}
    voltage::V
    charge::Q
    mc2::C
    harmon::Float64
    circumference::Float64
    phase_program::P
end

"""
    _prepare_nominal(base::ThinRFCavity, d::RFReferenceDependence, ref, turn) -> ThinRFCavity

The cavity's nominal for `turn` at the live reference `ref`
(`ReferenceParticle{Float64}`): the reference pair from `ref.E0` and the
payload's `mc2` through `reference_beta_gamma` and the strength through
`rf_strength` -- the calls, operands and order `_rf_normalized` applies to
the stored inputs at compile -- rounded to the cavity's `T` as
`ThinRFCavity(spec)` rounds; a harmon cavity's `k = 2 pi h beta0 / C` formed
as `_survey_rebind` forms it (src/tasks/Tasks.jl) and rounded as
`_attach_survey` rounds; the phase from the companion program when the
payload carries one, else `base.phase`; `method`, `L` and the survey channel
`ds_turn` carried verbatim.
"""
function _prepare_nominal(base::ThinRFCavity{M,T}, d::RFReferenceDependence, ref, turn) where {M,T}
    b, g = reference_beta_gamma(ref.E0, d.mc2)
    strength = rf_strength(; voltage=d.voltage, e0=ref.E0, charge=d.charge, beta0=b)
    beta0 = T(b)
    k = d.harmon == 0 ? base.k : T(2 * pi * d.harmon * beta0 / d.circumference)
    phase = d.phase_program === nothing ? base.phase : T(_program_value(d.phase_program, turn))
    return ThinRFCavity{M,T}(base.method, T(strength), k, phase, base.L, beta0, T(g), base.ds_turn)
end

"""
    _rf_reference_dependence(spec, charge, mc2, circumference, phase_program) -> RFReferenceDependence

The payload of a ring cavity spec on the voltage route: its stored `voltage`
with the given `charge` and `mc2` (the spec's own on the knob-built route, the
reference in scope's on the physical-input form), `harmon` from the spec
(`0.0` for a frequency cavity) and the bound circumference.
"""
function _rf_reference_dependence(spec::ElementSpec{:thin_rf_cavity}, charge, mc2, circumference::Real, phase_program)
    h = getparam(spec, :harmon, nothing)
    return RFReferenceDependence(param(spec, :voltage), charge, mc2, h === nothing ? 0.0 : Float64(h),
                                 Float64(circumference), phase_program)
end

# ---------------------------------------------------------------------------
# THIN ACCELERATING cavity -- Scope B, Bmad's `lcavity` to the element above's
# `rfcavity`. A separate KIND, not a flag (theory note §3): the two differ in
# their zero (`phase = 0` is on crest here and no-acceleration there), in
# their body trig (cos here, sin there), and in what happens to the reference
# -- this element CHANGES it, which is the entire point.
#
# The reference-energy channel, resolved per §6a's "elements carry ratios":
# the element never stores an energy. Construction folds (voltage, e0, mc2)
# into the dimensionless entry pair (beta0, gamma0), the entry-normalized
# strength qV/(P0_in c), and everything else -- the exit pair and the damping
# ratio rho = P0_in/P0_out -- is DERIVED from those at compile through
# `_accelerating_exit_pair`. The line's role is not to assign a P0 but to
# VALIDATE the declared chain: successive accelerating cavities must agree,
# exit pair to entry pair, and `_validate_reference_chain` (Tasks.jl) refuses
# a lattice whose declared references do not compose. Same information as
# Bmad's per-element p0c bookkeeping, opposite ownership -- declared and
# checked rather than stored and repaired (design note §5).
#
# Model boundaries, visible from the call site as Scope A's are:
#   * thin: one localised kick between two half drifts; no transit-time
#     factor, no RF focusing, no field map;
#   * relative time (§7): the phase is measured against the design arrival,
#     z1 = -c dt with the design particle at 0; no autoscale pass;
#   * no velocity-slip term: unlike the surveyed ring cavity above, this
#     kind does not bind ds_turn. Single-pass lines at accelerating
#     energies put that term at ~L_line * delta / gamma0^2, far below the
#     model's other boundaries; a low-energy front end that cares inherits
#     the F16 machinery (closed; record in docs/history/todo_ledger_archive.md);
#   * single-pass: a closed ring containing one is physically inconsistent
#     (the second turn's entry reference is no longer beta0), and the chain
#     validation cannot see ring closure -- multipass recirculation is the
#     knob-as-lord unrolling of the design note, not repetition.
# ---------------------------------------------------------------------------

"""
    ThinAcceleratingCavitySpec(frequency; voltage, e0, mc2, charge=1, phase=0, L=0)
    ThinAcceleratingCavitySpec(frequency; strength, gamma0, phase=0, L=0)
    ThinAcceleratingCavitySpec(frequency; voltage | strength, reference, phase=0, L=0)

A **thin accelerating** cavity — Bmad's `lcavity`, where `ThinRFCavitySpec`
is its `rfcavity`. The reference energy **changes across the element**:
`phase = 0` is **on crest** (maximum design gain `qV`), and the body is
`p_t += strength·cos(k·z₁ + phase)` — the different zero the ring cavity's
docstring promises. Units follow every RF element here: `frequency` in Hz,
`phase` in radians.

No second copy of the energy is stored (§6a): the voltage route stores
`voltage`, `e0`, `mc2` and `charge` as given and the compile folds them into
the entry-normalized `strength = qV/(P₀ᵢₙc)` and the entry pair `(β₀, γ₀)` (API
migration stage 6, as on `ThinRFCavitySpec`; the strength route stores
`strength` and the entry `gamma0`, and `beta0` is derived from it at compile:
ONE reference input, owner decision 4 of 2026-12-05, the `beta0` plus `gamma0`
spelling and `beta0` alone refused by name with the replacement, decision 6);
the exit pair and the damping ratio `ρ = P₀ᵢₙ/P₀ₒᵤₜ` are derived at compile. `voltage` alone is the physical-input form, its ENTRY
reference the executing beam's current reference or the compile context
`compile_runtime(spec; reference = ...)`, refused by name without either. The exit map
re-references: design gain subtracted from `p_t`, momenta rescaled by `ρ`
(`px, py` directly — this **is** adiabatic damping, det J = ρ³ exactly), and
the longitudinal pair converted back at the exit reference. The design
particle maps to itself exactly.

`reference = ReferenceParticle(; charge, mc2, E0 | p0c)` (design D12) is the
ENTRY reference spelled once, in place of `e0`, `mc2` and `charge` beside
`voltage` or of `gamma0` beside `strength`, exactly as on
`ThinRFCavitySpec`: the stored numbers are a Float64 flat call's bit for bit
(an untyped all-Float32 flat call stores Float32 where the reference stores
Float64, both compiling in Float64), the reference itself is not stored, a
flat reference keyword given beside it is
refused by name, and so is a `reference` that is not a `ReferenceParticle`;
`e0` given without `voltage` is refused by name rather than ignored. On the
strength route `reference` stores its particle, `mc2` and `charge`, beside
`gamma0` (its stored form, read back by a snapshot or the class form; the owner's answer 9 of 2026-12-08 at plan step 9's interview), and the beam
check holds the cavity to the executing beam's species, as on
`ThinRFCavitySpec` (the owner's answer 11 of 2026-12-08); a bare `gamma0` is
held to the beam's Lorentz factor only.

A line's declared references must compose: cavity `i+1`'s entry pair must be
cavity `i`'s exit pair, validated loudly when a task compiles the line.
Physics: `docs/theory/rf_cavity_and_reference_energy.md` (Scope B).

Numeric type as for `ThinRFCavitySpec`: the untyped form compiles in
`numeric_type(spec)`, the promotion over a `Float64` floor;
`ThinAcceleratingCavitySpec{T}(frequency; ...)` is the typed form (`Float32`
for a Float32 line).

Knob expressions (design D10) are accepted as for `ThinRFCavitySpec`: the
same parameters and the same compile re-check: the positive-frequency and
`gamma0 >= 1` checks (`_check_cavity_at_compile`, `_beta_from_gamma`) and the
exit-pair check (a design gain that keeps the reference above its rest energy)
run on the numbers at construction and again, by name, on the resolved values
at compile, so a knob strength that decelerates the reference is refused at
`compile_runtime` (stage 2 review of unit C, finding 4: until then a knob
strength of -5 compiled and tracked with an exit gamma below -1).

The stored ENTRY reference keys (`gamma0`; `e0`, `mc2`, `charge`), as on
`ThinRFCavitySpec`: $(_REFERENCE_KEY_NOTHING_RULE)
"""
abstract type ThinAcceleratingCavitySpec{T} end

default_method(::Type{ElementSpec{:thin_accelerating_cavity}}) = NonSymplectic6DMap()

# An abstract type rather than a bare function, like every friendly
# constructor: the metadata registry keys them by type (the recorded
# BeamLine lesson).
function ThinAcceleratingCavitySpec(frequency; numeric_type=nothing, kwargs...)
    # A positional convenience: `frequency` given twice is refused by name (stage 1).
    _refuse_positional_duplicate("ThinAcceleratingCavitySpec", :frequency, kwargs)
    numeric_type === nothing ||
        return ThinAcceleratingCavitySpec{numeric_type}(frequency; kwargs...)
    return ElementSpec{:thin_accelerating_cavity}(
        _spec_params(; _accelerating_cavity_params(frequency; kwargs...)...))
end
function (::Type{ThinAcceleratingCavitySpec{T}})(frequency; kwargs...) where {T}
    _refuse_positional_duplicate("ThinAcceleratingCavitySpec{$(T)}", :frequency, kwargs)
    return ElementSpec{:thin_accelerating_cavity}(
        _typed_cavity_params(T, _accelerating_cavity_params(frequency; kwargs...)))
end

# The stored parameters of both forms (the RF cavity's `_rf_cavity_params`
# twin): the derivation and every refusal, shared.
function _accelerating_cavity_params(frequency;
                      strength=nothing, beta0=_NOT_GIVEN, gamma0=_NOT_GIVEN,
                      voltage=nothing, e0=_NOT_GIVEN, mc2=_NOT_GIVEN, charge=_NOT_GIVEN,
                      reference=nothing,
                      phase=0, L=0, tracking_method=NonSymplectic6DMap(), kwargs...)
    # The removed spellings first, before anything is derived or built (owner
    # decisions 4 and 6, 2026-12-05): `beta0` is no input on any route.
    _refuse_removed_beta0("ThinAcceleratingCavitySpec", beta0, gamma0, voltage, reference)
    # `reference = ReferenceParticle(...)` as on the ring cavity (design D12):
    # the ENTRY reference, flat keywords beside it refused by name, `charge`
    # defaulted to 1 after the fold (`_fold_reference`).
    # The physical-input form (stage 6, ruling 42): the voltage stored, the
    # ENTRY reference the executing beam's at compile.
    if _rf_physical_input_form("ThinAcceleratingCavitySpec", voltage, reference;
                               strength, gamma0, e0, mc2, charge)
        frequency isa AbstractKnobExpression ||
            frequency > 0 || throw(ArgumentError("frequency must be positive, got $frequency"))
        T = _cavity_eltype(voltage, frequency, phase, L)
        return (; frequency=_as_number_or_expression(T, frequency), voltage=voltage,
                  phase=_as_number_or_expression(T, phase), L=_as_number_or_expression(T, L),
                  tracking_method=tracking_method, kwargs...)
    end
    gamma0, e0, mc2, charge = _fold_reference("ThinAcceleratingCavitySpec", reference, voltage;
                                              gamma0, e0, mc2, charge)
    # The voltage route stores its inputs as given (stage 6, ruling 36); the
    # triple derived here runs the eager checks and the compile derives it
    # again. The strength route derives `beta0` from `gamma0` here for the
    # exit-pair check, and again at compile (owner decision 4).
    strength, beta0, gamma0, inputs = _cavity_reference_route("ThinAcceleratingCavitySpec", strength, gamma0,
                                                             voltage, e0, mc2, charge)
    # The eager checks run on numbers; a knob expression resolves at compile
    # (design D10; the docstring names what the compile re-checks).
    frequency isa AbstractKnobExpression ||
        frequency > 0 || throw(ArgumentError("frequency must be positive, got $frequency"))
    # The exit pair must exist: a cavity whose design gain decelerates the
    # reference to or below its rest energy declares no particle at all.
    if !any(v -> v isa AbstractKnobExpression, (strength, beta0, phase, gamma0))
        gE = 1 + strength * beta0 * cos(phase)
        gamma0 * gE > 1 || throw(ArgumentError(
            "the design gain decelerates the reference below its rest energy: \
             gamma0 * (1 + strength*beta0*cos(phase)) = $(gamma0 * gE) <= 1"))
    end
    T = _cavity_eltype(strength, frequency, phase, L, beta0, gamma0)
    normalized = inputs === nothing ?
        (; strength=_as_number_or_expression(T, strength), gamma0=_stored_reference_input(T, gamma0),
           _strength_route_particle(mc2, charge)...) :
        inputs
    return (; frequency=_as_number_or_expression(T, frequency), normalized...,
              phase=_as_number_or_expression(T, phase), L=_as_number_or_expression(T, L),
              tracking_method=tracking_method, kwargs...)
end

"""
    ThinAcceleratingCavitySpec(; frequency, ...)

Keyword form, for reflection and `parameter_schema` round trips.
"""
ThinAcceleratingCavitySpec(; frequency, kwargs...) =
    ThinAcceleratingCavitySpec(frequency; kwargs...)
(::Type{ThinAcceleratingCavitySpec{T}})(; frequency, kwargs...) where {T} =
    ThinAcceleratingCavitySpec{T}(frequency; kwargs...)

"""
    _accelerating_exit_pair(strength, phase, beta0, gamma0)

The exit reference `(β₁, γ₁)` of an accelerating cavity, derived — never
stored — from its dimensionless declaration: `E_out/E_in = 1 + strength·β₀·cos(phase)`
(since `qV/E_in = strength·β₀`), so `γ₁ = γ₀·E_out/E_in` and
`β₁ = √((γ₁-1)(γ₁+1))/γ₁`, the well-conditioned form. One function serves the
runtime compile and the line's chain validation, so the two cannot disagree.
"""
function _accelerating_exit_pair(strength, phase, beta0, gamma0)
    gamma1 = gamma0 * (1 + strength * beta0 * cos(phase))
    beta1 = sqrt((gamma1 - 1) * (gamma1 + 1)) / gamma1
    return beta1, gamma1
end

"""
    ThinAcceleratingCavity{M,T}

Runtime accelerating cavity: one on-crest-zeroed longitudinal kick between
two half drifts, after which the reference energy is different.

Holds only **dimensionless** numbers, like every element here: the
entry-normalized strength, the entry pair, and — derived at compile, never
stored on the spec — the exit pair and the damping ratio
`rho = P0_in/P0_out` that the exit map applies to `px`, `py` and the
longitudinal momentum (`det J = rho^3` exactly; adiabatic damping).
"""
struct ThinAcceleratingCavity{M<:AbstractTrackingMethod,T<:Number} <: AbstractTrackOp
    method::M
    strength::T      # qV/(P0_in c), entry-normalized
    k::T             # 2*pi*frequency/c
    phase::T         # radians; 0 = on crest
    L::T
    beta0::T         # entry reference pair
    gamma0::T
    beta1::T         # exit reference pair, derived at compile
    gamma1::T
    rho::T           # P0_in/P0_out = (beta0*gamma0)/(beta1*gamma1)
end

function ThinAcceleratingCavity(spec::ElementSpec{:thin_accelerating_cavity},
                  method::AbstractTrackingMethod=tracking_method(spec))
    T = numeric_type(spec)
    f = T(param(spec, :frequency))
    k = T(2) * T(pi) * f / T(CLIGHT)
    # The normalized triple: `strength` and `gamma0` stored by the strength
    # route, derived from the stored physical inputs by the voltage route
    # (stage 6), `beta0` derived from `gamma0` on both (owner decision 4,
    # 2026-12-05; `_rf_normalized`).
    s_derived, b_derived, g_derived = _rf_normalized("ThinAcceleratingCavitySpec", spec)
    strength = T(s_derived)
    phase = T(getparam(spec, :phase, 0))
    beta0 = T(b_derived)
    gamma0 = T(g_derived)
    # The construction path's checks, on the values the compile reads (a knob
    # strength resolves only here, the flexible form is checked only here):
    # the entry gamma0, then the exit pair, which must exist as a particle
    # (stage 2 review of unit C, finding 4: a knob strength of -5 compiled
    # and tracked with an exit gamma below -1, -1 died in the sqrt below).
    _check_cavity_at_compile("ThinAcceleratingCavitySpec", f, gamma0)
    gE = 1 + strength * beta0 * cos(phase)
    real(gamma0 * gE) > 1 || throw(ArgumentError(
        "ThinAcceleratingCavitySpec: the design gain decelerates the reference below its rest energy " *
        "(the values at compile): gamma0 * (1 + strength*beta0*cos(phase)) = $(gamma0 * gE) <= 1 with " *
        "strength = $(strength), phase = $(phase), beta0 = $(beta0), gamma0 = $(gamma0)"))
    beta1, gamma1 = _accelerating_exit_pair(strength, phase, beta0, gamma0)
    return ThinAcceleratingCavity{typeof(method),T}(
        method, strength, k, phase, T(getparam(spec, :L, 0)),
        beta0, gamma0, beta1, gamma1,
        (beta0 * gamma0) / (beta1 * gamma1))
end

"""
The asymmetric sandwich (theory note §6): entry conversion at the entry pair,
the cos-body kick, re-referencing, exit conversion at the exit pair.

Re-referencing is three exact steps: subtract the design gain
(`p_t` is measured from the reference, and the reference just gained
`strength·cos(phase)`), rescale the longitudinal momentum by `ρ` (it is
normalized to `P₀`, which changed), and rescale `px`, `py` by `ρ` for the
same reason — the last is adiabatic damping, and the map's determinant is
`ρ³` exactly (one factor per canonical pair), which is what "symplectic only
after rescaling" means concretely. `z₁ = -cΔt` itself is continuous: the
element is thin, so no time passes, and relative time (§7) needs no offset
because the design particle defines the clock on both sides. The design
particle `(z₁, p_t) = (0, 0)` maps to `(0, 0)` exactly.
"""
@inline function _acc_kick(elem::ThinAcceleratingCavity, x, px, y, py, z, pz)
    # A cavity with no voltage is exactly nothing: rho == 1 by construction,
    # but the conversion round trip costs ~4e-16, so return untouched input
    # exactly as the ring cavity does.
    iszero(elem.strength) && return (x, px, y, py, z, pz)
    z1, pt = convert_longitudinal(PATHLENGTH_DELTA => TIME_ENERGY, z, pz;
                                  beta0=elem.beta0, gamma0=elem.gamma0)
    pt += elem.strength * cos(elem.k * z1 + elem.phase)
    pt = (pt - elem.strength * cos(elem.phase)) * elem.rho
    zn, pzn = convert_longitudinal(TIME_ENERGY => PATHLENGTH_DELTA, z1, pt;
                                   beta0=elem.beta1, gamma0=elem.gamma1)
    return x, px * elem.rho, y, py * elem.rho, zn, pzn
end

@inline function track_particle(::NonSymplectic6DMap, elem::ThinAcceleratingCavity{M,T},
                                x, px, y, py, z, pz) where {M,T}
    if iszero(elem.L)
        return _acc_kick(elem, x, px, y, py, z, pz)
    end
    # Drift-kick-drift; the convention-#3 drift carries no reference factor,
    # so the same map serves both sides of the energy step.
    half = elem.L / 2
    x, px, y, py, z, pz = _lattice_drift(Val(false), zero(T), half, x, px, y, py, z, pz)
    x, px, y, py, z, pz = _acc_kick(elem, x, px, y, py, z, pz)
    return _lattice_drift(Val(false), zero(T), half, x, px, y, py, z, pz)
end

@inline (elem::ThinAcceleratingCavity)(x, px, y, py, z, pz) =
    track_particle(elem.method, elem, x, px, y, py, z, pz)

# Cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl).
function _cross_backend_rounding(op::ThinAcceleratingCavity)
    thick = !iszero(op.L)
    if iszero(op.strength)
        thick && return _rounding_class(untouched=(:px, :py, :pz), ulp=(:x, :y, :z), ulp_bound=8, ulp_bound_float32=4,
            turns=1, regime="a thick accelerating cavity at zero voltage, one pass",
            why="an accelerating cavity at zero voltage is its two drift halves, the shared straight drift `_lattice_drift(Val(false))`, whose `x + px/ps0 L` the device may fuse into one fma")
        return _rounding_class(untouched=_COORDINATE_NAMES, ulp_bound_float32=0, turns=1, regime="a thin accelerating cavity at zero voltage: the identity",
                               why="a thin accelerating cavity at zero voltage: the identity")
    end
    return _rounding_class(untouched=thick ? () : (:x, :y), bitwise=(:px, :py),
                           ulp=thick ? (:x, :y, :z, :pz) : (:z, :pz), ulp_bound=128, ulp_bound_float32=128,
        turns=1, regime=thick ? "a thick accelerating cavity, one pass" : "a thin accelerating cavity, one pass",
        why="`pt += V cos(k z1 + phase)` on each backend's libm, then `(pt - V cos(phase)) rho` cancels the design gain, so one ulp of the O(V) cosine is many ulps of the O(1e-3) pz (16 ulps of scale in one pass on the 1.3 GHz example, 31.5 on the backend script's 51 MeV instance; 25% of 1e5 particles part) and z follows through the exit conversion; px, py are one multiply by rho each" *
            (thick ? "; the drift halves read the kicked pz into x and y" : ""))
end

# No turn-modulation rule on this kind (turn-modulation stage 3 decision): the
# accelerating cavity is SINGLE-PASS -- a closed ring containing one is
# physically inconsistent (the model boundaries above) -- and a turn-by-turn
# modulation is a property of a ring element seen once per turn. It declares
# no `phase_noise` / `strength_noise`, has no `_turn_modulation_wrap` method,
# and compiles to exactly the runtime object it always did; the suite's kind
# tripwire derives the modulated kinds from the wrap's methods, so this kind
# is absent from that set by construction rather than by a hand list.
@element_spec begin
    kind = :thin_accelerating_cavity
    spec_type = ElementSpec{:thin_accelerating_cavity}
    friendly_constructor = ThinAcceleratingCavitySpec
    runtime_type = ThinAcceleratingCavity
    description = "Thin accelerating cavity (Bmad's lcavity): one localised on-crest-zeroed kick that changes the reference energy, with exact re-referencing and adiabatic damping at the exit."
    keywords = [:harmonic, :thick_element, :acceleration, :quasi_symplectic]
    # NonSymplectic6DMap is the PHYSICS DECLARATION, not an implementation
    # shortcut: det J = rho^3 != 1, so declaring Symplectic6DMap would claim
    # an obligation the map deliberately does not meet -- and the derived
    # symplecticity tripwire (U4-8) refuses exactly that claim. The Lorentz
    # boost pair set the precedent. The map's own exact laws (det J = rho^3;
    # symplectic after undoing the rescale of px, py, pt by rho in the exit
    # pair's canonical coordinates) are both pinned in the suite's testset
    # "Accelerating cavity changes the reference exactly (Scope B)" -- the
    # second since 2026-10-22 (fix batch 4a lead D8); until then this comment
    # claimed both while only the determinant was pinned.
    tracking_methods = [NonSymplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [PlaceholderAnalysis]
    parameters = (
        frequency=ParamMeta(type=Union{Nothing,Real}, required=true, unit="Hz", meaning="RF frequency, in Hz as every RF element here takes it"),
        strength=ParamMeta(type=Union{Nothing,Real}, default=nothing, meaning="dimensionless kick qV/(P0_in c), normalized to the ENTRY reference. The STRENGTH route stores it with gamma0; the VOLTAGE route stores voltage, e0, mc2 and charge and derives it at compile (API migration stage 6); the exit reference and the damping ratio rho are derived from it at compile, so no absolute energy is ever stored as a second copy of the reference (theory note Sec. 6a)"),
        phase=ParamMeta(type=Real, default=0, unit="rad", meaning="RF phase in radians, entering as cos(k*z1 + phase): phase = 0 is ON CREST, maximum design gain -- the accelerating cavity's natural zero, deliberately different from ThinRFCavitySpec's no-gain zero"),
        gamma0=ParamMeta(type=Union{Nothing,Real}, default=nothing, meaning="ENTRY reference Lorentz factor E0/mc2, dimensionless: the strength route's ONE reference input (owner decision 4, 2026-12-05), stored as given and at least 1 (refused by name below 1, at construction for a number and at compile for a knob expression); absent on the voltage route, which derives it at compile from e0/mc2. The ENTRY reference velocity beta0 = sqrt((gamma0 - 1)(gamma0 + 1))/gamma0 is DERIVED from it at compile and kept on the compiled cavity; the exit pair is derived from both, and a line validates that successive accelerating cavities' declarations compose. beta0 is no parameter: a beta0 keyword, assignment, placement override or snapshot key is refused by name with this replacement (removed in the API cleanup, owner decision 6). " * _REFERENCE_KEY_NOTHING_RULE),
        voltage=ParamMeta(type=Union{Nothing,Real}, default=nothing, unit="V", meaning="peak voltage in volts, the voltage route's physical input, stored as given (API migration stage 6) with e0, mc2 and charge, from which the compile derives the entry-normalized strength and the entry pair, bit for bit the strength-built element's. Alone, with none of e0, mc2, charge, gamma0 or reference, it is the PHYSICAL-INPUT form, whose ENTRY reference is the executing beam's current reference or the compile context compile_runtime(spec; reference = ...), refused by name without either"),
        e0=ParamMeta(type=Union{Nothing,Real}, default=nothing, unit="eV", meaning="the voltage route's ENTRY reference TOTAL energy in eV (reference = ReferenceParticle(...) stores its E0 here), stored as given; absent on the strength route and on the physical-input form. " * _REFERENCE_KEY_NOTHING_RULE),
        mc2=ParamMeta(type=Union{Nothing,Real}, default=nothing, unit="eV", meaning="the ENTRY reference particle's rest energy in eV, stored as given: on the voltage route an input of the derived strength and pair; on the strength route, beside gamma0, the particle gamma0 names (reference = ReferenceParticle(...) stores it; given directly beside strength and gamma0 it is read as that stored form, the form a snapshot or the class form hands back, documented as the stored form only; the owner's answers 11 and 9 of 2026-12-08), read by no number of the map and by the beam check, which holds the cavity to the executing beam's species; absent on a strength route given a bare gamma0 and on the physical-input form. " * _REFERENCE_KEY_NOTHING_RULE),
        charge=ParamMeta(type=Union{Nothing,Real}, default=nothing, meaning="the ENTRY reference particle's charge in units of the elementary charge, signed, stored as given (1 when the flat keywords leave it out): on the voltage route an input of the derived strength; on the strength route, with mc2 beside gamma0, the particle's charge, read by the beam check's species half only (the owner's answer 11 of 2026-12-08; refused without mc2); absent on a strength route given a bare gamma0, and on the physical-input form, which takes it from the reference in scope. " * _REFERENCE_KEY_NOTHING_RULE),
        L=ParamMeta(type=Real, default=0, unit="m", meaning="cavity length, buying DRIFT SPACE only, exactly as the ring cavity's L does: one localised kick at the centre, no transit-time factor, no RF focusing"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=NonSymplectic6DMap(), meaning="per-element tracking method; NonSymplectic6DMap because det J = rho^3 -- the honest declaration for a deliberately damping map, the Lorentz-boost precedent"),
        _PLACEMENT_PARAMS...,
    )
    # Registry example at a typical beam (plan step 8, the owner's answer 14 of 2026-12-08; 275 GeV protons, the GPU
    # survey's fixed point; values and sources in that batch's record): the typical beam's reference (a 1 GeV electron
    # until then, which tracked a 275 GeV proton beam silently before the beam-versus-cavity check).
    example = ThinAcceleratingCavitySpec(1.3e9; voltage=25.0e6, e0=275.0e9, mc2=PMASS_EV)
    construction_help = "Friendly constructor: ThinAcceleratingCavitySpec(frequency; voltage, e0, mc2, charge=1, phase=0, L=0) or ThinAcceleratingCavitySpec(frequency; strength, gamma0, phase=0, L=0, tracking_method=NonSymplectic6DMap()), or either with reference = ReferenceParticle(; charge, mc2, E0 | p0c) as the ENTRY reference in place of the flat reference keywords (design D12, as on ThinRFCavitySpec: gamma0 beside strength, e0/mc2/charge beside voltage; ONE reference input, owner decision 4 of 2026-12-05: gamma0 or the energy, never beta0, which the compile derives from gamma0 and the compiled cavity keeps, the beta0 plus gamma0 spelling and beta0 alone refused by name with the replacement on every route (removed in the API cleanup, owner decision 6), a moving reference the one value check on it, gamma0 finite and above 1; the voltage route stores voltage, e0, mc2 and charge as given (the reference's with reference = ...) and the compile derives the entry-normalized strength and the entry pair from them, bit for bit the strength-built element's (API migration stage 6), the strength route stores strength and gamma0, and with reference = ... also the reference's particle, mc2 and charge, beside gamma0 (the stored form, which a snapshot or the class form reads back, documented as the stored form only; the owner's answers 11 and 9 of 2026-12-08), which the beam check holds to the executing beam's species, a bare gamma0 being held to its Lorentz factor only, the reference object itself is not stored, a flat reference keyword given beside reference is refused by name, as is a reference that is not a ReferenceParticle); e0 is read on the voltage route only, and one given without voltage is refused by name rather than ignored, as are mc2 or charge without gamma0 and charge without mc2; voltage ALONE is the PHYSICAL-INPUT form, its ENTRY reference the executing beam's current reference under execute!(task, beam) or the compile context compile_runtime(spec; reference = ReferenceParticle(...)), refused by name without either. A THIN ACCELERATING cavity -- Bmad's lcavity, where ThinRFCavitySpec is its rfcavity -- so the reference energy CHANGES across the element and phase = 0 is ON CREST (body cos(k*z1 + phase)), the different zero the ring cavity's help promises. e0/mc2 are the ENTRY reference; the exit pair and the damping ratio rho = P0_in/P0_out are DERIVED at compile (from the stored entry energy on the voltage route, from strength and gamma0 on the strength route), so the compiled element carries ratios only and nothing on it can disagree with the reference energy (the beam's reference.E0; theory note Sec. 6a: elements carry ratios). The exit map subtracts the design gain, rescales px, py and the longitudinal momentum by rho -- adiabatic damping, det J = rho^3 exactly -- and converts the longitudinal pair at the exit reference; the design particle maps to itself exactly. A task-compiled line VALIDATES the declared chain: each accelerating cavity's entry pair must match the previous one's derived exit pair, refused loudly otherwise. Model boundaries: thin (one kick, L buys drift space, no transit-time factor, no RF focusing), relative time with no autoscale pass, no velocity-slip term (single-pass lines at accelerating energies put it far below the model's other boundaries; tracked in todo.md), and SINGLE-PASS -- a closed ring containing one is physically inconsistent, and multipass recirculation is the knob-per-pass unrolling of docs/design/survey_and_reference_channel.md, not repetition. Physics: docs/theory/rf_cavity_and_reference_energy.md (Scope B). Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form ThinAcceleratingCavitySpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end
