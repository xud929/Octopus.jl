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
            return _rounding_class(untouched=(:px, :py, :pz), ulp=(:x, :y, :z), ulp_bound=slip ? 16 : 8,
                why="a cavity at zero voltage is its two drift halves: the straight drift's fused `x + px/ps0 L` (see LatticeMagnet)" *
                    (slip ? ", with the surveyed slip `z + ds_turn g(pz)` between them (3 ulps of z's scale measured at 2.5 GeV, ds_turn = 100 m)" : ""))
        end
        slip && return _rounding_class(untouched=(:x, :px, :y, :py, :pz), ulp=(:z,), ulp_bound=8,
            why="a surveyed cavity at zero voltage is its slip alone: `z + ds_turn g(pz)`, the product fused into the add on the device and the `beta0 pt` terms of g likewise (2 ulps of z's scale measured at 2.5 GeV, ds_turn = 100 m; bitwise at 275 GeV); x, px, y, py, pz are never written")
        return _rounding_class(untouched=_COORDINATE_NAMES, why="a bare thin cavity at zero voltage: the identity")
    end
    return _rounding_class(untouched=thick ? (:px, :py) : (:x, :px, :y, :py),
                           ulp=thick ? (:x, :y, :z, :pz) : (:z, :pz), ulp_bound=8,
        why="the kick `pt += V sin(k z1 + phase)` on each backend's libm (935 of 1e5 particles part in pz by one ulp) and z through the kicked particle's velocity in the conversion back to path length (25 of 1e5); a surveyed cavity adds the slip `ds_turn g(pz)` to z before the kick; " *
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
    ThinRFCavitySpec(frequency; strength, beta0, gamma0, phase=0, L=0)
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

The second form is the friendly one: give a voltage and the beam's `e0`/`mc2`
and the spec stores the dimensionless results. **The energy is an argument, not
a field** — nothing here can drift out of step with the reference energy (the
beam's `reference.E0` since API migration stage 4), because nothing here
remembers it.

Reference particle (design D12, `docs/design/machine_description.md`):
`reference = ReferenceParticle(; charge, mc2, E0 | p0c)` stands in for the
flat reference keywords on either route -- for `beta0` and `gamma0` beside
`strength`, for `e0`, `mc2` and `charge` beside `voltage` -- and the spec
stores the numbers a flat call with Float64 inputs stores, bit for bit
(`reference_beta_gamma(reference)` is the same derivation; an untyped
all-Float32 flat call stores Float32 where the reference stores Float64, both
compiling in Float64); the reference itself is not stored, so the element and
everything downstream are unchanged.
A flat reference keyword given beside `reference` is refused by name, whatever
its value, and so is a `reference` that is not a `ReferenceParticle`. The flat
keywords stay accepted on their own; `e0`, `mc2` and `charge` are read on the
`voltage` route only, and one given without `voltage` is refused by name
rather than ignored (2026-11-25; before that it built with the keyword unread).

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
`frequency`, `strength`, `phase`, `L`, `beta0`, `gamma0`, `voltage`, `e0` and
`mc2` accept a knob expression. A number is converted as before; an expression
is stored, and the `voltage` derivation builds `beta0`, `gamma0` and
`strength` as expression trees (`_reference_pair_fold`, `_rf_strength_fold`),
so the stored pair stays consistent by construction. The eager checks --
a positive frequency, the reference-pair consistency, `gamma0 >= 1` -- run
on numbers here, and the compile constructor repeats them by name on the
values it reads (`_check_cavity_at_compile`), so a knob resolving out of
range, or a flexible-form literal never checked here, is refused at
`compile_runtime` and never tracks (stage 2 review of unit C, finding 3: until
then a knob frequency of -1 and a knob `beta0 = 0.5` beside `gamma0 = 293`
compiled and tracked). `harmon` is refused as an expression, by name.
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
    return ElementSpec{:thin_rf_cavity}(_typed_spec_params(T; _rf_cavity_params(frequency; kwargs...)...))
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
    _reference_pair_fold(e0, mc2) -> (beta0, gamma0)

`reference_beta_gamma(e0, mc2)` for numbers; with a knob expression in either,
the same derivation as whitelisted expression trees, `gamma0 = e0 / mc2` and
`beta0 = sqrt((gamma0 - 1) * (gamma0 + 1)) / gamma0`, so the stored pair is
consistent by construction and resolves at compile (design D10). The
`gamma >= 1` refusal of `reference_beta` runs on numbers only: the compile
constructors re-check `gamma0 >= 1` on the resolved pair
(`_check_cavity_at_compile`), but a knob `e0` resolving below `mc2` dies
before that, in the tree's `sqrt` of a negative number at resolve -- a
`DomainError`, not a refusal by name.
"""
function _reference_pair_fold(e0, mc2)
    (e0 isa AbstractKnobExpression || mc2 isa AbstractKnobExpression) ||
        return reference_beta_gamma(e0, mc2)
    g = _knob_arith(:/, e0, mc2)
    beta = _knob_arith(:/, _knob_arith(:sqrt, _knob_arith(:*, _knob_arith(:-, g, 1),
                                                           _knob_arith(:+, g, 1))), g)
    return beta, g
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

"""
    _Ungiven, _UNGIVEN, _given(x)

The "not given" marker of the cavity constructors' flat reference keywords
(`beta0`, `gamma0`, `e0`, `mc2`, `charge`), which default to `_UNGIVEN` so that
PRESENCE is read, not value: an explicit `nothing` is a given value and meets
the refusals a wrong number meets, never a silent default (until the review of
unit R2, 2026-11-25, a flat `charge = nothing` on the voltage route meant
charge 1 and `charge = nothing` beside `reference` was accepted silently). A
private singleton rather than `nothing`, because `nothing` is a value a caller
can write; `_given(x)` is the one test of presence.
"""
struct _Ungiven end
const _UNGIVEN = _Ungiven()
_given(x) = x !== _UNGIVEN

"""
    _fold_reference(source, reference, voltage; beta0, gamma0, e0, mc2, charge)
        -> (beta0, gamma0, e0, mc2, charge)

The cavity constructors' reading of `reference` (design D12,
`docs/design/machine_description.md`): a `ReferenceParticle` stands in for the
flat reference keywords. With `reference = nothing` the flat keywords pass
through, `charge` defaulting to 1 as before; the five flat keywords default to
`_UNGIVEN`, so presence is read, not value, and an explicit `nothing` (no
number) is refused by name on the pass-through rather than read as absent. With a
`ReferenceParticle`, the `strength` route gets
`beta0, gamma0 = reference_beta_gamma(reference)` and the `voltage` route gets
`e0`, `mc2` and `charge` from its fields, the pair then derived by the same
`_reference_pair_fold` a flat call uses -- the same `reference_beta_gamma(E0, mc2)`,
so the stored numbers are a Float64 flat call's bit for bit (an untyped
all-Float32 flat call stores Float32 where the reference stores Float64).
Refused by name: any of
`beta0`, `gamma0`, `e0`, `mc2`, `charge` given beside `reference`, whatever its
value (the reference fixes all five; a second spelling is a second place to be
wrong), and a `reference` that is not a `ReferenceParticle`. Nothing of the
reference itself is stored: the element keeps the flat `beta0`/`gamma0` (and
the derived `strength`), so nothing downstream changes. On the pass-through,
`e0`, `mc2` or `charge` given without `voltage` is refused by name
(`_check_voltage_route_keywords`) rather than ignored. `ReferenceParticle`
lives in `src/beam/reference.jl`, included after the elements, hence the `isa`
here rather than a dispatch.
"""
function _fold_reference(source::AbstractString, reference, voltage;
                         beta0, gamma0, e0, mc2, charge)
    if reference === nothing
        # A given value must be a number or a knob expression: an explicit
        # `nothing` (or anything else that is no number) is refused by name
        # here, where a wrong number meets its refusals below, never read as
        # "not given". Ungiven keywords pass on as `nothing`, the downstream
        # route checks' spelling of absence.
        for (name, value) in ((:beta0, beta0), (:gamma0, gamma0), (:e0, e0), (:mc2, mc2),
                              (:charge, charge))
            _given(value) && !(value isa Number || value isa AbstractKnobExpression) &&
                throw(ArgumentError(
                    "$source: `$name` must be a number (or a knob expression); got \
                     $(repr(value)). Leave it out to take the default, or give \
                     `reference = ReferenceParticle(...)`"))
        end
        voltage === nothing && _check_voltage_route_keywords(source; e0, mc2, charge)
        return (_given(beta0) ? beta0 : nothing), (_given(gamma0) ? gamma0 : nothing),
               (_given(e0) ? e0 : nothing), (_given(mc2) ? mc2 : nothing),
               (_given(charge) ? charge : 1)
    end
    reference isa ReferenceParticle || throw(ArgumentError(
        "$source: `reference` must be a ReferenceParticle (ReferenceParticle(; charge, mc2, \
         E0 | p0c), design D12); got $(repr(reference))"))
    for (name, value) in ((:beta0, beta0), (:gamma0, gamma0), (:e0, e0), (:mc2, mc2),
                          (:charge, charge))
        _given(value) && throw(ArgumentError(
            "$source: `$name` was given beside `reference`; the reference particle fixes \
             beta0, gamma0, e0, mc2 and charge, so drop `$name` and let `reference` supply \
             it, or drop `reference` and give the flat keywords"))
    end
    voltage === nothing || return nothing, nothing, reference.E0, reference.mc2, reference.charge
    b, g = reference_beta_gamma(reference)
    return b, g, nothing, nothing, 1
end

"""
    _check_voltage_route_keywords(source; e0, mc2, charge)

The strength route's refusal of the voltage route's keywords. `e0`, `mc2` and
`charge` are read only where `voltage` is given (`strength = charge * voltage /
(beta0 * e0)`, the pair from `e0` and `mc2`), so one given without `voltage` is
refused by name instead of being ignored: until 2026-11-25 a
`ThinRFCavitySpec(f; strength, beta0, gamma0, e0 = ...)` built silently with
the `e0` unread (the R2 neighbour finding of the reference-particle batch). The
message lists every such keyword given, says what reads them, and gives the
remedy; `charge` keeps its default of 1 when not given (`_UNGIVEN` here).
"""
function _check_voltage_route_keywords(source::AbstractString; e0, mc2, charge)
    given = [name for (name, value) in ((:e0, e0), (:mc2, mc2), (:charge, charge))
             if _given(value)]
    isempty(given) && return nothing
    throw(ArgumentError(
        "$source: " * join(("`$n`" for n in given), ", ") * " given without `voltage`; e0, \
         mc2 and charge are read on the voltage route only (strength = charge * voltage / \
         (beta0 * e0), beta0 and gamma0 from e0 and mc2) and would otherwise be ignored: give \
         `voltage` with them, or drop them and give `strength` with `beta0` and `gamma0`; \
         `reference = ReferenceParticle(; charge, mc2, E0 | p0c)` is the spelling that carries \
         all three"))
end

# The stored parameters of both forms: the strength derivation, the
# reference-pair refusal and the rule coercion, shared so the two forms cannot
# drift apart.
function _rf_cavity_params(frequency;
                      strength=nothing, beta0=_UNGIVEN, gamma0=_UNGIVEN,
                      voltage=nothing, e0=_UNGIVEN, mc2=_UNGIVEN, charge=_UNGIVEN,
                      reference=nothing,
                      phase=0, L=0, phase_noise=nothing, strength_noise=nothing,
                      tracking_method=Symplectic6DMap(), kwargs...)
    # `reference = ReferenceParticle(...)` stands in for the flat reference
    # keywords (design D12): a flat keyword given beside it is refused by name,
    # and `charge` takes its default of 1 here, once the fold has seen whether
    # it was given (`_fold_reference`).
    beta0, gamma0, e0, mc2, charge = _fold_reference("ThinRFCavitySpec", reference, voltage;
                                                     beta0, gamma0, e0, mc2, charge)
    if voltage !== nothing
        (e0 === nothing || mc2 === nothing) && throw(ArgumentError(
            "ThinRFCavitySpec with `voltage` also needs `e0` and `mc2`, so the \
             dimensionless strength and beta0 can be derived; or give \
             `strength`, `beta0` and `gamma0` directly"))
        strength === nothing || throw(ArgumentError(
            "give either `voltage` (with e0, mc2) or `strength`, not both"))
        (beta0 === nothing && gamma0 === nothing) || throw(ArgumentError(
            "give either `voltage` (with e0, mc2 — beta0 and gamma0 are derived " *
            "from them) or `strength` with explicit `beta0`/`gamma0`, not a mix; " *
            "explicit values here were previously overwritten silently"))
        beta0, gamma0 = _reference_pair_fold(e0, mc2)
        strength = _rf_strength_fold(voltage, e0, charge, beta0)
    end
    strength === nothing && throw(ArgumentError(
        "ThinRFCavitySpec needs either `voltage` with `e0` and `mc2`, or `strength` \
         with `beta0` and `gamma0` (a `reference = ReferenceParticle(...)` stands in \
         for e0/mc2 or for beta0/gamma0)"))
    (beta0 === nothing || gamma0 === nothing) && throw(ArgumentError(
        "ThinRFCavitySpec needs `beta0` and `gamma0`; derive them with \
         reference_beta_gamma(e0, mc2), or give `reference = ReferenceParticle(...)`"))
    # The eager checks run on numbers; a knob expression resolves at compile
    # (design D10; the docstring names what the compile re-checks).
    frequency isa AbstractKnobExpression ||
        frequency > 0 || throw(ArgumentError("frequency must be positive, got $frequency"))
    # beta0 and gamma0 are two views of ONE reference energy. Supplied
    # separately they can disagree, and this element is the only place in the
    # repository where a caller hands over both by hand -- the `voltage` branch
    # above derives them together from `reference_beta_gamma`. An inconsistent
    # pair used to be accepted and produced a quietly non-symplectic map; this
    # spec's own contract fixture carried `beta0=0.99, gamma0=100.0`, which is
    # no particle at all (2026-08-05_b audit, U14-4).
    (beta0 isa AbstractKnobExpression || gamma0 isa AbstractKnobExpression) ||
        _check_reference_pair(beta0, gamma0; source="ThinRFCavitySpec")
    T = _cavity_eltype(strength, frequency, phase, L, beta0, gamma0)
    # The two rule parameters are stored coerced, as the crab cavity stores
    # its tuples: `nothing` when inactive, so `params(spec)` lists them and a
    # keyword rebuild round-trips; the harmon keyword form builds through this
    # method and inherits them.
    return (; frequency=_as_number_or_expression(T, frequency),
              strength=_as_number_or_expression(T, strength),
              phase=_as_number_or_expression(T, phase), L=_as_number_or_expression(T, L),
              beta0=_as_number_or_expression(T, beta0), gamma0=_as_number_or_expression(T, gamma0),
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
        # strength derivation, the reference-pair refusal -- is shared by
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
    b_stored = param(spec, :beta0)
    g_stored = param(spec, :gamma0)
    beta0 = T(b_stored)
    gamma0 = T(g_stored)
    # A harmon cavity has no frequency until a line's circumference resolves
    # it: k stays NaN out of a bare compile, `_bind_survey` fills it, and the
    # kick refuses to run on NaN rather than track garbage (Sec. 9 item 3).
    _check_cavity_at_compile("ThinRFCavitySpec", f === nothing ? nothing : T(f), beta0, gamma0,
                             max(_rounding_unit(b_stored), _rounding_unit(g_stored)))
    k = f === nothing ? T(NaN) : T(2) * T(pi) * T(f) / T(CLIGHT)
    return ThinRFCavity{typeof(method),T}(
        method, T(param(spec, :strength)), k, T(getparam(spec, :phase, 0)),
        T(getparam(spec, :L, 0)), beta0, gamma0,
        T(NaN))
end

"""
    _check_cavity_at_compile(source, frequency, beta0, gamma0, stored_unit)

The value checks of the cavity construction paths, re-run on the values the
compile reads. The friendly constructors check the NUMBERS they are given (a
positive frequency, `_check_reference_pair`, `gamma0 >= 1` through
`reference_beta`); a knob expression resolves only at compile (design D10),
and the flexible form `ElementSpec{kind}(; ...)` checks nothing, so this is
the one site both routes pass (stage 2 review of unit C, findings 3 and 4: a
knob frequency of -1 and a knob `beta0 = 0.5` beside `gamma0 = 293` compiled
and tracked, the quietly non-symplectic pair of U14-4 back through the knob
door). `frequency` is `nothing` for a harmon cavity, bound later.

The compile reads the pair in the cavity's numeric type `T`, and the pair is
consistent only to the rounding of the floating type it was derived and
stored in: the typed form `ThinRFCavitySpec{Float32}` rounds a Float64 pair
to Float32, and the untyped form given Float32 `voltage`, `e0` and `mc2`
derives the pair in Float32 arithmetic, stores it as Float32 and compiles in
Float64 (the promotion floor). Rounding is relative (`|d| <= eps/2` of the
value), and the residual `R = 1/beta0^2 - 1/(beta0 gamma0)^2 - 1` moves by
`|dR/dbeta0| |dbeta0| <= (2/beta0)(eps/2)beta0 = eps` and `|dR/dgamma0|
|dgamma0| <= (2/(beta0^2 gamma0^3))(eps/2)gamma0 = eps/(beta0 gamma0)^2`;
the derivation and the evaluation of `R` add a few `eps` more, so the pair is
allowed `4 eps (1 + 1/(beta0 gamma0)^2)` on top of the construction
tolerance, with `eps` the coarser of the stored pair's rounding unit
(`stored_unit`, `_rounding_unit` of the stored values) and `eps(T)`: 4.8e-7
for a Float32-stored pair (measured residuals 4.1e-8 for the untyped Float32
derivation), below 5e-16 for a Float64 one, whose stored pair IS the
construction-checked pair. A Float64-typed cavity whose pair was derived from
Float32 inputs stores that Float32-level inconsistency as Float64 and is
refused here; the remedy in the message is to give the inputs in the spec's
precision. The refusals name the parameter and quote the resolved values.
"""
function _check_cavity_at_compile(source::AbstractString, frequency, beta0, gamma0, stored_unit)
    frequency === nothing || (isfinite(frequency) && real(frequency) > 0) || throw(ArgumentError(
        "$(source): frequency must be positive and finite, got $(frequency) (the value at compile; a knob " *
        "frequency resolves here, the flexible form is checked only here)"))
    real(gamma0) >= 1 || throw(ArgumentError(
        "$(source): gamma0 = $(gamma0) is below 1 (the value at compile). The reference gamma is E0/mc2 " *
        "with E0 the TOTAL energy, not the kinetic energy; a pair with a negative gamma0 satisfies the " *
        "beta0/gamma0 identity and is no particle either"))
    residual = reference_pair_residual(beta0, gamma0)
    allowance = 4 * max(stored_unit, eps(real(typeof(beta0)))) * (1 + inv(abs2(beta0 * gamma0)))
    abs(real(residual)) <= _REFERENCE_PAIR_TOLERANCE + allowance || throw(ArgumentError(
        "$(source): beta0 = $(beta0) and gamma0 = $(gamma0) (the values at compile) are not the same " *
        "reference particle. They must satisfy beta0^2 = (gamma0^2-1)/gamma0^2; this pair leaves " *
        "1/beta0^2 - 1/(beta0*gamma0)^2 - 1 = $(residual) against an allowance of " *
        "$(_REFERENCE_PAIR_TOLERANCE + allowance), and gamma0 = $(gamma0) implies beta0 = " *
        "$(sqrt((gamma0 - 1) * (gamma0 + 1)) / gamma0). An inconsistent pair gives a map that is not " *
        "symplectic; derive both from the energy with reference_beta_gamma(E0, mc2) in the spec's precision " *
        "(a pair derived from Float32 voltage/e0/mc2 is consistent to Float32 rounding only), or put the " *
        "knob on e0 so the pair is one expression tree"))
    return nothing
end

# The rounding unit of a stored value: `eps` of the floating type its own type
# rounds in (an integer counts as Float64, a complex or dual value as its real
# part's type), the precision a stored reference pair is consistent to.
_rounding_unit(x) = eps(float(real(typeof(x))))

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
        strength=ParamMeta(type=Real, required=true, meaning="dimensionless kick qV/(P0 c): the change in p_t per unit sin. Derived from voltage and e0 by the friendly constructor, so no absolute energy is stored on the element and nothing can disagree with the reference energy (the beam's reference.E0)"),
        phase=ParamMeta(type=Real, default=0, unit="rad", meaning="RF phase in radians, entering as the additive `k*z1 + phase` with z1 the TIME_ENERGY coordinate (z/beta in the tracked convention; coincides with ThinCrabCavity's k*z only at beta = 1). phase = 0 gives no net acceleration, which is a ring's natural zero; an accelerating cavity is a different element with a different zero"),
        beta0=ParamMeta(type=Real, required=true, meaning="reference velocity, dimensionless. Needed by the coordinate conversions and by the energy-to-momentum factor; it is what distinguishes a proton ring from an electron ring and what the ultrarelativistic approximation throws away"),
        gamma0=ParamMeta(type=Real, required=true, meaning="reference Lorentz factor, dimensionless. With beta0, fixes the exact conversion between longitudinal conventions"),
        L=ParamMeta(type=Real, default=0, unit="m", meaning="cavity length, which buys DRIFT SPACE only: the kick stays a single localised impulse at the centre, as AT's CavityPass does, so a lattice gets the right arc positions without the element pretending to integrate the field. L = 0 is the exact limit of that rather than a separate model. No transit-time factor and no RF focusing; the velocity slip is the survey channel's (ds_turn, bound when a task compiles the line and applied whatever the voltage), not L's -- see the element docstring"),
        phase_noise=ParamMeta(type=Union{Nothing,AbstractTurnRule}, unit="rad", default=nothing, meaning="turn-by-turn additive phase modulation: nothing (inactive) or ONE rule (WhiteNoise, PinkNoise, TurnTable, SpectralNoise -- the last resolving to a TurnTable at compile_runtime) realised once per turn on the host by the TurnModulated wrap at compile_runtime, never read by the kernel; the phase is a scalar, so a tuple is refused; see src/elements/turn_modulated.jl"),
        strength_noise=ParamMeta(type=Union{Nothing,AbstractTurnRule}, default=nothing, meaning="turn-by-turn RELATIVE modulation of the strength qV/(P0 c), dimensionless: nothing (inactive) or ONE rule (WhiteNoise, PinkNoise, TurnTable, SpectralNoise -- the last resolving to a TurnTable at compile_runtime), the strength being a scalar, whose realised per-turn value d scales the strength to strength (1 + d) -- one voltage driver (relative, 2026-10-15); a WhiteNoise sigma is the relative voltage jitter's rms itself and a TurnTable holds relative factors"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,
    )
    example = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV)
    construction_help = "Friendly constructor: ThinRFCavitySpec(frequency; voltage, e0, mc2, charge=1, phase=0, L=0) or ThinRFCavitySpec(frequency; strength, beta0, gamma0, phase=0, L=0, tracking_method=Symplectic6DMap()), or either with reference = ReferenceParticle(; charge, mc2, E0 | p0c) in place of the flat reference keywords (design D12: beta0/gamma0 beside strength, e0/mc2/charge beside voltage; the stored beta0, gamma0 and strength are a Float64 flat call's bit for bit (an untyped all-Float32 flat call stores Float32 where the reference stores Float64, both compiling in Float64) and the reference itself is not stored; a flat reference keyword given beside reference is refused by name, as is a reference that is not a ReferenceParticle); e0, mc2 and charge are read on the voltage route only, and one given without voltage is refused by name rather than ignored; keyword-only alternative ThinRFCavitySpec(harmon=h; ...) stores the harmonic number instead of a frequency -- f = h*beta0*c/C resolves against the line's total arc length when a task compiles the line, and a harmon cavity compiled bare throws at its first kick rather than guess a circumference (give exactly one of frequency/harmon). Turn-by-turn modulation: phase_noise and strength_noise are each nothing (inactive, the default) or ONE rule, WhiteNoise(sigma; rng_id), PinkNoise(sigma; rng_id, octaves), TurnTable(offsets; name) or SpectralNoise(sigma, band, spectrum; rng_id, turns), which resolves to a TurnTable when the line compiles -- the phase and the strength are scalars, so a tuple is refused -- whose realised per-turn value (an offset in rad added to the phase for phase_noise; for strength_noise a dimensionless relative factor d scaling the strength to strength (1 + d), one voltage driver, so a relative voltage jitter's rms is the rule's sigma itself and a table holds relative factors -- relative, 2026-10-15) is applied once per turn by the TurnModulated wrap that compile_runtime builds, never by the kernel; the survey binding (ds_turn, a harmon cavity's k) is carried into every realised cavity. Numeric type: the compiled cavity is numeric_type(spec), the promotion of the parameters over a Float64 floor for the untyped form, so Float32 inputs compile to a Float64 cavity and nothing is narrowed; ThinRFCavitySpec{Float32}(frequency; ...) is the typed form (numeric_type = Float32 stored), the Float32 cavity, where a Float64 turn table is refused rather than promoted. A THIN RF cavity WITHOUT acceleration -- Bmad's rfcavity, not its lcavity -- so the reference energy is constant through it and phase = 0 is no net acceleration. Thin means ONE localised kick: L buys drift space so the cavity occupies its proper arc length, but there is no transit-time factor and no RF focusing, the same standing as ThinCrabCavity and ThinMultipole. THIRD model boundary, CONDITIONAL since the F16 closure (2026-08-14): a cavity compiled BARE -- outside a task line -- has no velocity-slip term, so a ring it closes has slip factor alpha_c alone, missing -1/gamma0^2 (the recorded 1.84x synchrotron-tune error at a 2.5 GeV proton with alpha_c = 0.2, and the wrong side of transition whenever alpha_c < 1/gamma0^2). A cavity compiled THROUGH A TASK LINE is bound to the geometric survey and applies the exact velocity slip as a symplectic z-shift ds_turn*(beta/beta0 - 1) before its kick, closing the ring with the full eta = alpha_c - 1/gamma0^2 on every path and backend -- whatever the voltage, so a survey-bound cavity at zero voltage is its slip share alone and only a BARE cavity at zero voltage is exactly the identity (F-91, 2026-10-19); a cavity inside a kept-whole own-state sub-line is surveyed through the line and bound like one at task level (since 2026-10-18; before that it was refused loudly at compile). Physics: docs/theory/arc_survey_and_velocity_slip.md. Frequency in Hz and phase in radians, matching ThinCrabCavity so that `phase` means one thing across every RF element. The energy is an ARGUMENT and not a field: voltage and e0 are reduced to a dimensionless strength at construction, so nothing on the element can disagree with the reference energy (the beam's reference.E0; a design reference is the machine's saved data). The body is written in the TIME_ENERGY convention and conjugated back by convert_longitudinal, which is why there is no beta factor in it. Design: docs/theory/rf_cavity_and_reference_energy.md. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form ThinRFCavitySpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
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
    ThinAcceleratingCavitySpec(frequency; strength, beta0, gamma0, phase=0, L=0)
    ThinAcceleratingCavitySpec(frequency; voltage | strength, reference, phase=0, L=0)

A **thin accelerating** cavity — Bmad's `lcavity`, where `ThinRFCavitySpec`
is its `rfcavity`. The reference energy **changes across the element**:
`phase = 0` is **on crest** (maximum design gain `qV`), and the body is
`p_t += strength·cos(k·z₁ + phase)` — the different zero the ring cavity's
docstring promises. Units follow every RF element here: `frequency` in Hz,
`phase` in radians.

No energy is stored (§6a): `voltage`/`e0`/`mc2` fold at construction into the
entry-normalized `strength = qV/(P₀ᵢₙc)` and the entry pair `(β₀, γ₀)`; the
exit pair and the damping ratio `ρ = P₀ᵢₙ/P₀ₒᵤₜ` are derived. The exit map
re-references: design gain subtracted from `p_t`, momenta rescaled by `ρ`
(`px, py` directly — this **is** adiabatic damping, det J = ρ³ exactly), and
the longitudinal pair converted back at the exit reference. The design
particle maps to itself exactly.

`reference = ReferenceParticle(; charge, mc2, E0 | p0c)` (design D12) is the
ENTRY reference spelled once, in place of `e0`, `mc2` and `charge` beside
`voltage` or of `beta0` and `gamma0` beside `strength`, exactly as on
`ThinRFCavitySpec`: the stored numbers are a Float64 flat call's bit for bit
(an untyped all-Float32 flat call stores Float32 where the reference stores
Float64, both compiling in Float64), the reference itself is not stored, a
flat reference keyword given beside it is
refused by name, and so is a `reference` that is not a `ReferenceParticle`;
`e0`, `mc2` or `charge` given without `voltage` is refused by name rather than
ignored.

A line's declared references must compose: cavity `i+1`'s entry pair must be
cavity `i`'s exit pair, validated loudly when a task compiles the line.
Physics: `docs/theory/rf_cavity_and_reference_energy.md` (Scope B).

Numeric type as for `ThinRFCavitySpec`: the untyped form compiles in
`numeric_type(spec)`, the promotion over a `Float64` floor;
`ThinAcceleratingCavitySpec{T}(frequency; ...)` is the typed form (`Float32`
for a Float32 line).

Knob expressions (design D10) are accepted as for `ThinRFCavitySpec`: the
same parameters, the same `voltage` derivation as expression trees, and the
same compile re-check: the positive-frequency, reference-pair and
`gamma0 >= 1` checks (`_check_cavity_at_compile`) and the exit-pair check (a
design gain that keeps the reference above its rest energy) run on the numbers
at construction and again, by name, on the resolved values at compile, so a
knob strength that decelerates the reference is refused at `compile_runtime`
(stage 2 review of unit C, finding 4: until then a knob strength of -5
compiled and tracked with an exit gamma below -1).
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
        _typed_spec_params(T; _accelerating_cavity_params(frequency; kwargs...)...))
end

# The stored parameters of both forms (the RF cavity's `_rf_cavity_params`
# twin): the derivation and every refusal, shared.
function _accelerating_cavity_params(frequency;
                      strength=nothing, beta0=_UNGIVEN, gamma0=_UNGIVEN,
                      voltage=nothing, e0=_UNGIVEN, mc2=_UNGIVEN, charge=_UNGIVEN,
                      reference=nothing,
                      phase=0, L=0, tracking_method=NonSymplectic6DMap(), kwargs...)
    # `reference = ReferenceParticle(...)` as on the ring cavity (design D12):
    # the ENTRY reference, flat keywords beside it refused by name, `charge`
    # defaulted to 1 after the fold (`_fold_reference`).
    beta0, gamma0, e0, mc2, charge = _fold_reference("ThinAcceleratingCavitySpec", reference,
                                                     voltage; beta0, gamma0, e0, mc2, charge)
    if voltage !== nothing
        (e0 === nothing || mc2 === nothing) && throw(ArgumentError(
            "ThinAcceleratingCavitySpec with `voltage` also needs `e0` and `mc2` \
             (the ENTRY reference energy); or give `strength`, `beta0`, `gamma0` \
             directly"))
        strength === nothing || throw(ArgumentError(
            "give either `voltage` (with e0, mc2) or `strength`, not both"))
        (beta0 === nothing && gamma0 === nothing) || throw(ArgumentError(
            "give either `voltage` (with e0, mc2 — beta0 and gamma0 are derived) \
             or `strength` with explicit `beta0`/`gamma0`, not a mix"))
        beta0, gamma0 = _reference_pair_fold(e0, mc2)
        strength = _rf_strength_fold(voltage, e0, charge, beta0)
    end
    strength === nothing && throw(ArgumentError(
        "ThinAcceleratingCavitySpec needs either `voltage` with `e0` and `mc2`, \
         or `strength` with `beta0` and `gamma0` (a `reference = ReferenceParticle(...)` \
         stands in for e0/mc2 or for beta0/gamma0)"))
    (beta0 === nothing || gamma0 === nothing) && throw(ArgumentError(
        "ThinAcceleratingCavitySpec needs `beta0` and `gamma0`; derive them with \
         reference_beta_gamma(e0, mc2), or give `reference = ReferenceParticle(...)`"))
    # The eager checks run on numbers; a knob expression resolves at compile
    # (design D10; the docstring names what the compile re-checks).
    frequency isa AbstractKnobExpression ||
        frequency > 0 || throw(ArgumentError("frequency must be positive, got $frequency"))
    (beta0 isa AbstractKnobExpression || gamma0 isa AbstractKnobExpression) ||
        _check_reference_pair(beta0, gamma0; source="ThinAcceleratingCavitySpec")
    # The exit pair must exist: a cavity whose design gain decelerates the
    # reference to or below its rest energy declares no particle at all.
    if !any(v -> v isa AbstractKnobExpression, (strength, beta0, phase, gamma0))
        gE = 1 + strength * beta0 * cos(phase)
        gamma0 * gE > 1 || throw(ArgumentError(
            "the design gain decelerates the reference below its rest energy: \
             gamma0 * (1 + strength*beta0*cos(phase)) = $(gamma0 * gE) <= 1"))
    end
    T = _cavity_eltype(strength, frequency, phase, L, beta0, gamma0)
    return (; frequency=_as_number_or_expression(T, frequency),
              strength=_as_number_or_expression(T, strength),
              phase=_as_number_or_expression(T, phase), L=_as_number_or_expression(T, L),
              beta0=_as_number_or_expression(T, beta0), gamma0=_as_number_or_expression(T, gamma0),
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
    strength = T(param(spec, :strength))
    phase = T(getparam(spec, :phase, 0))
    b_stored = param(spec, :beta0)
    g_stored = param(spec, :gamma0)
    beta0 = T(b_stored)
    gamma0 = T(g_stored)
    # The construction path's checks, on the values the compile reads (a knob
    # strength resolves only here, the flexible form is checked only here):
    # the entry pair, then the exit pair, which must exist as a particle
    # (stage 2 review of unit C, finding 4: a knob strength of -5 compiled
    # and tracked with an exit gamma below -1, -1 died in the sqrt below).
    _check_cavity_at_compile("ThinAcceleratingCavitySpec", f, beta0, gamma0,
                             max(_rounding_unit(b_stored), _rounding_unit(g_stored)))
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
        thick && return _rounding_class(untouched=(:px, :py, :pz), ulp=(:x, :y, :z), ulp_bound=8,
            why="an accelerating cavity at zero voltage is its two drift halves (see LatticeMagnet)")
        return _rounding_class(untouched=_COORDINATE_NAMES, why="a thin accelerating cavity at zero voltage: the identity")
    end
    return _rounding_class(untouched=thick ? () : (:x, :y), bitwise=(:px, :py),
                           ulp=thick ? (:x, :y, :z, :pz) : (:z, :pz), ulp_bound=128,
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
        strength=ParamMeta(type=Real, required=true, meaning="dimensionless kick qV/(P0_in c), normalized to the ENTRY reference. Derived from voltage and e0 by the friendly constructor; the exit reference and the damping ratio rho are derived from it at compile, so no absolute energy is ever stored (theory note Sec. 6a)"),
        phase=ParamMeta(type=Real, default=0, unit="rad", meaning="RF phase in radians, entering as cos(k*z1 + phase): phase = 0 is ON CREST, maximum design gain -- the accelerating cavity's natural zero, deliberately different from ThinRFCavitySpec's no-gain zero"),
        beta0=ParamMeta(type=Real, required=true, meaning="ENTRY reference velocity, dimensionless. The exit pair is derived, and a line validates that successive accelerating cavities' declarations compose"),
        gamma0=ParamMeta(type=Real, required=true, meaning="ENTRY reference Lorentz factor, dimensionless"),
        L=ParamMeta(type=Real, default=0, unit="m", meaning="cavity length, buying DRIFT SPACE only, exactly as the ring cavity's L does: one localised kick at the centre, no transit-time factor, no RF focusing"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=NonSymplectic6DMap(), meaning="per-element tracking method; NonSymplectic6DMap because det J = rho^3 -- the honest declaration for a deliberately damping map, the Lorentz-boost precedent"),
        _PLACEMENT_PARAMS...,
    )
    example = ThinAcceleratingCavitySpec(1.3e9; voltage=25.0e6, e0=1.0e9, mc2=EMASS_EV)
    construction_help = "Friendly constructor: ThinAcceleratingCavitySpec(frequency; voltage, e0, mc2, charge=1, phase=0, L=0) or ThinAcceleratingCavitySpec(frequency; strength, beta0, gamma0, phase=0, L=0, tracking_method=NonSymplectic6DMap()), or either with reference = ReferenceParticle(; charge, mc2, E0 | p0c) as the ENTRY reference in place of the flat reference keywords (design D12, as on ThinRFCavitySpec: beta0/gamma0 beside strength, e0/mc2/charge beside voltage; the stored numbers are a Float64 flat call's bit for bit (an untyped all-Float32 flat call stores Float32 where the reference stores Float64, both compiling in Float64), the reference itself is not stored, a flat reference keyword given beside reference is refused by name, as is a reference that is not a ReferenceParticle); e0, mc2 and charge are read on the voltage route only, and one given without voltage is refused by name rather than ignored. A THIN ACCELERATING cavity -- Bmad's lcavity, where ThinRFCavitySpec is its rfcavity -- so the reference energy CHANGES across the element and phase = 0 is ON CREST (body cos(k*z1 + phase)), the different zero the ring cavity's help promises. e0/mc2 are the ENTRY reference; the exit pair and the damping ratio rho = P0_in/P0_out are DERIVED at compile from the stored dimensionless numbers, so no absolute energy is stored and nothing can disagree with the reference energy (the beam's reference.E0; theory note Sec. 6a: elements carry ratios). The exit map subtracts the design gain, rescales px, py and the longitudinal momentum by rho -- adiabatic damping, det J = rho^3 exactly -- and converts the longitudinal pair at the exit reference; the design particle maps to itself exactly. A task-compiled line VALIDATES the declared chain: each accelerating cavity's entry pair must match the previous one's derived exit pair, refused loudly otherwise. Model boundaries: thin (one kick, L buys drift space, no transit-time factor, no RF focusing), relative time with no autoscale pass, no velocity-slip term (single-pass lines at accelerating energies put it far below the model's other boundaries; tracked in todo.md), and SINGLE-PASS -- a closed ring containing one is physically inconsistent, and multipass recirculation is the knob-per-pass unrolling of docs/design/survey_and_reference_channel.md, not repetition. Physics: docs/theory/rf_cavity_and_reference_energy.md (Scope B). Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form ThinAcceleratingCavitySpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end
