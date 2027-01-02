# Octopus Docstring Entry Points

Source docstrings and generated metadata are the public API reference. Use this
file only as a map to the right help query.

## Load Octopus

```julia
include("src/Octopus.jl")
using .Octopus
```

## Discover Objects

```julia
summarize_registry()
build_registry()
example_catalog()                 # the curated scripts, as Example objects
example_script_path(entry)        # one entry's script, resolved
```

The generated inventory is `docs/registry_snapshot.md`; its Examples section
lists the catalogue entries with their categories and objects. Regenerate it
with:

```julia
write_registry_snapshot()
```

## Construct Beams

```julia
?Beam
?BeamParams
?Phase6DRep
?beam_initialization_option_schema
```

`Beam(N, policy; distribution=:gaussian, ...)` preserves the Gaussian default.
Use `distribution=:uniform, lower=lo, upper=hi` for random points in a physical
6D box. For a Cartesian grid, omit `N`:
`Beam(policy; lower=lo, upper=hi, grid_size=counts)` or `grid_step=spacing`.
The six-component order is `(x, px, y, py, z, pz)`; `grid_size` counts points,
and their product determines the macroparticle count. See the
[initialization design](design/beam_initialization.md) for the decisions behind
the API; `?Beam` owns the endpoint and inactive-option rules.

The beam's species and energy come from a reference particle as one object
(a lattice carries none since API migration stage 4C: the beam does, and a
design reference is saved machine data, "Snapshot A Machine" below), the
recommended spelling since the reference batch (design D12,
record `docs/history/machine_description_reference_2026_11_25.md`). Since API
migration stage 4 (`design/api_reference_and_task_interfaces.md`) that
reference is the beam's one physical record: the flat `charge`, `mc2`, `E0`,
all three together, are its other spelling and build it, so the beam is the
same bit for bit either way:

```julia
ref  = ReferenceParticle(:proton; E0 = 275e9)      # or (; charge, mc2, E0 | p0c | gamma0 | brho)
beam = Beam(N, policy; reference = ref, npart = npart, ...)   # r0 comes with the reference; npart stays a keyword
```

`reference` replaces `charge`, `mc2` and `E0` on every constructor form, the
bounded and grid forms included; any of the three given beside it, whatever
its value, is refused by name before anything is drawn or activated, as is a
`reference` that is not a `ReferenceParticle`. `r0` is no longer a keyword
(R3 of `design/machine_description_followups.md`, 2026-11-26): the classical
radius `RE * ME0 / mc2` comes with the reference (the flat spelling's
included), bit for bit the value scripts used to type, and `r0 = ` is refused by
name. `npart` stays the one beam-level physical input: when a strong-strong
task derives its kick scale from the beams (no `kbb1`/`kbb2` on the solver),
a reference-built beam without `npart` is refused by name before the first
turn and a flat beam without it warns once per task, and a zero `charge`,
`mc2` or `r0` entering the derived scale is refused by name (R5); the
derived scales appear in `configuration_report(task, beam1, beam2)` under
the solver's `kbb1`/`kbb2` entries; the rule reads how the beam was spelled
(`beam.reference_spelling`, `:reference` or `:flat`), so a flat beam keeps its
warning although it now carries a reference. A partial flat set, or a
complete one the reference refuses, is refused by name with both remedies (a
valid reference, or none). With neither spelling the beam is coordinate-only
(`beam.reference === nothing`): it tracks, and a consumer that needs a
physical factor refuses it by name unless its scales are explicit (`kbb1`,
`kbb2`, `luminosity_scale` on a strong-strong solver; `kbb`, `klum` on a
strong beam). The record is `beam.reference` and `beam.npart` (the
population as given, `Float64`; `beam.npart_given`, `beam.n_global`); a bare
`beam.reference = x` is refused by name, and `beam.params`, the view of the
values in the coordinate type deprecated since stage 4, was removed in the API
cleanup (owner decision 6, 2026-12-05) and is refused by name, naming
`beam.reference` and `beam.npart`. Since API
migration stage 6 (ruling 38) `beam.reference` is the beam's CURRENT
reference, moved by the executor alone: at a completed window boundary of a
ramped line (the program's energy for the next turn) and after a single pass
through an accelerating line (the chain's exit reference, the normalization
the exit map left the coordinates in); `beam.construction_reference`, a
constant field equal to `reference` at construction, is the reference the
beam was built on. A derived Gaussian kick reads the weak beam's current
energy at the strong beam's own position, on a single pass through
accelerating cavities as on every turn of a reference program. The element entries in the compile receipt
are the nominal scales. The turn record gives the inputs to replay.
The `:strong_beam_scale` receipt keeps the window entrance energy in
`weak.E0_current` and the construction value in `weak.E0`. Strong-strong
collisions likewise use each kicked beam's local energy, including after
an upstream gain on a single pass. An accelerating line without its own
program still requires one pass starting at turn zero.

`Beam(rep, backend; reference, npart)` adopts an existing `Phase6DRep` as a
beam held whole, the replacement of the removed positional
`Beam{B,P,R}(params, rep)`. The reference itself (R4) takes a
species preset (`:proton`, `:electron`, `:positron`) or `charge` and `mc2`,
exactly one of `E0`, `p0c`, `gamma0` or `brho` (a number or a knob
expression), and stores the derived `p0c`, `gamma0`, `beta0`, `brho` and
`r0` once (`ref.brho`, `ref.beta0`); the key typed is the stored parameter
(`reference_energy(ref)` returns its value, `ref.energy_key` its name), so two
references typed through different keys are not `==`.
`reference` is a beam-parameter keyword documented on `?Beam`, not an entry of
`beam_initialization_option_schema`, which enumerates the receipt-bearing
options that decide how the coordinates are drawn: the distribution and
bounds, the Gaussian class (`beta`, `alpha`, `emit`, `cutoff`) and the RNG
class (`rng_id`, `rng`; plan step 5b). The `:beam_initialization` receipt
records each as the value the draw read: `rng_id` the stream drawn (`nothing`
when an explicit `rng` drew) beside `requested_rng_id`, `rng` the explicit
generator's type. The receipt also records `rebuilt=false` for a fresh draw
or grid and `rebuilt=true` for a successful `Beam(recipe, ...)`. This flag
belongs to the execution. The recipe stays the same on replay on the same
backend. A failed rebuild emits no successful initialization receipt.

For a counter draw, both backends apply normalization, coupling, dispersion
and offsets on the host before the final transfer. Matching seed, method,
stream, options and coordinate precision give identical initial coordinates
on CPU and CUDA. Explicit generators keep their own sampling behavior.

Every beam carries how it was built, `beam.recipe`, a `BeamRecipe` (plan step
9 part (c); a record like `ReferenceParticle`, not a Core Object): the form
(`:gaussian`, `:uniform`, `:grid`, or `:adopted` for `Beam(rep, backend)`),
the whole beam's macroparticle count, the coordinate type and backend, the
resolved options of the form in the coordinate type (the Gaussian maps
`coupling`, `mode`, `eta`, `zeta`, `initial_offset` included), the random
stream (the counter RNG's seed and method at the draw, the stream drawn and
the id requested, or an explicit generator's type as its printed name, a
`String` never resolved on reading), the construction
reference with its spelling, `npart`, `npart_given`, and `reproducible`. The
`:beam_initialization` receipt is derived from it. `Beam(recipe,
policy_or_backend)` rebuilds a reproducible recipe's beam bit for bit (the
same coordinates, reference and population; the recipe's seed and method are
read, the process's global RNG settings are left as they are), and refuses by
name a recipe that is not (an explicit `rng`, whose state is not recorded; an
adopted representation, whose coordinates were given). A recipe saves as
`Machine.data` through the saved-data codec, type for type. It records how a
beam was built, not its current state: a tracked beam, or one changed in
place, keeps its build recipe.

A beam matched to a lattice point takes the point's optics as one object, the
recommended spelling (design D15; the flat `beta`, `alpha`, `zeta`, `eta`, `R`
keywords remain as the stored representation and for scripts written before
the point):

```julia
?LinearOptics
?EdwardsTengTwiss
?CanonicalDispersion
?advance_phase
?slope_dispersion
?dispersion_h
```

```julia
ip = LinearOptics(; beta=(0.8, 0.072, 90.9), alpha=(0, 0, 0), R=(0, 0, 0, 0),
                  zeta=(0, 0, 0, 0), eta=(0, 0, 0, 0), mu=(0.0, 0.0, 0.0), frame=:IR6)
beam = Beam(N, policy; optics=ip, emit=(11.28e-9, 1.0e-9, 39.6e-6))   # rms mode emittances [m rad, m rad, m]
```

`LinearOptics` is the shared linear-optics value object
([design](design/linear_optics.md)): an `EdwardsTengTwiss` (three-plane
`beta`, `alpha`, the Edwards-Teng coupling matrix `R` and its `form`) and a
`CanonicalDispersion` (the canonical `zeta`, `eta`), optionally placed by its
mode phases `mu` in a named `frame`. `Beam(; optics=o)` flattens it into
`beta`, `alpha`, the coupling coefficients, `mode`, `eta` and `zeta`; giving any
of those beside `optics` is refused by name. The same object feeds
`Linear6DSpec(o1, o2)`, `ChromaticityKickSpec(; optics=)`,
`LumpedRadSpec(; optics=)` and `GaussianStrongBeamSpec(; optics=)` (see "Construct
Elements"), and `linear_optics(result)` builds one from a Twiss analysis (see
"Analyses"). Its parts make the elementary maps: `XYCouplingSpec(o.twiss)`,
`MomentumDispersionSpec(o.dispersion)` and `CrabDispersionSpec(o.dispersion)`
(untyped or `{T}`) take their coefficients, and the coupling map its `mode`,
from the object; a keyword for one of those beside the object is refused by
name, as `Linear6DSpec(o1, o2)` refuses an optics keyword beside its points.

`emit = (eps1, eps2, eps3)` gives a Gaussian beam's size (API migration
stage 3, the convention stated on `?LinearOptics`): the geometric rms
emittances of the point's three decoupled modes, in its mode order (a form-2
point's mode 1 is its y-dominant mode), neither normalized emittances nor
projected laboratory-plane sizes. The decoupled position variance of mode `i`
is `beta[i] * emit[i]`; the laboratory second moments are
`N diag(eps1, eps1, eps2, eps2, eps3, eps3) N'` for the point's normalizer `N`.
`eps1`, `eps2` are in m rad; `eps3` is in m, the rms area of the decoupled
`(z, delta = dP/P0)` pair, which is `eps3 * beta0 * E0 / c` in eV s (derived
on `?LinearOptics`). A negative, non-finite, `Bool` or non-numeric entry is
refused by name before any stream or policy effect; zero is a zero-size plane;
with no size keyword the decoupled sizes are 1. The radiation element takes
its equilibrium emittance the same way (`LumpedRadSpec(; optics=o, emit)`).
The size `sigma = (sx, sy, sz)`, the decoupled rms sizes, deprecated on both
since stage 3, was removed in the API cleanup (owner decision 6, 2026-12-05)
and is refused by name on both. For ordinary sizes, use
`emit = sigma .^ 2 ./ o.twiss.beta`. A stored radiation `sigma` in a
raw spec, override or old machine file also raises an error. When
the diagnostic has numeric sizes and beta, it computes the suggested
emittances in wider arithmetic before rounding them to Float64.
This avoids overflow or underflow while squaring a size. Compilation
still forms `beta[i] * emit[i]` in the element’s precision.
For the old damping-only sentinel `sigma = (-1, -1, -1)`, drop
`sigma` and any accompanying `is_excitation = true`. See “Describe A
Lattice” for the file migration steps.

The beam's per-draw `seed`, deprecated for the global
seed, was removed in the same cleanup and is refused by name: seed the counter
RNG once per process, `set_global_rng!(seed = ...)`, and give each beam its own
stream with `rng_id`.

## Construct Elements

Start with:

```julia
element_help()
element_help(:thin_crab_cavity)
element_help(ThinCrabCavitySpec)
```

For a shared amplitude error on the two crab-cavity planes see
[Turn Modulation](#turn-modulation) and `element_help(:thin_crab_cavity)`.

Then use focused metadata queries when needed:

```julia
parameter_schema(ThinCrabCavitySpec)
example_spec(ThinCrabCavitySpec)
construction_help(ThinCrabCavitySpec)
supported_tracking_methods(ThinCrabCavitySpec)
```

Every friendly constructor has one canonical spelling, all keywords:
`QuadrupoleSpec(; L=0.5, k1=0.3)`. The other spellings are conveniences that
reach the same builder and its checks: a positional argument means the
keyword of that name (`ThinRFCavitySpec(f; ...)` is `ThinRFCavitySpec(;
frequency=f, ...)`, `LorentzBoostSpec(angle)` is `LorentzBoostSpec(;
angle)`), and a typed form `Spec{T}(...)` means `Spec(...; numeric_type=T)`.
A value given twice is refused by name, never resolved silently: a keyword of
the same name beside the positional argument, a `numeric_type` keyword unequal
to `T` beside `Spec{T}`, `harmon` beside the RF cavity's positional frequency
(stage 1 of the API migration, `design/api_reference_and_task_interfaces.md`).

The crab cavity infers its harmonic count `N` from the nonempty `strengthX`,
`strengthY` and `phase` collections. Their lengths must agree with each
other and with any explicit `N`. Omitted or empty tuples are zero-filled.
When no collection determines the count, give `N` (`N = 0` is the identity cavity). `N` is a non-negative
integer, never a `Bool` or a float. These spellings build one spec:

```julia
ThinCrabCavitySpec(; frequency=394.0e6, strengthX=(2.0e-3, 1.0e-3))       # canonical, N = 2 inferred
ThinCrabCavitySpec(394.0e6; strengthX=(2.0e-3, 1.0e-3))                   # positional frequency
ThinCrabCavitySpec{2}(; frequency=394.0e6, strengthX=(2.0e-3, 1.0e-3))    # N as the type parameter
ThinCrabCavitySpec(; frequency=394.0e6, N=2, strengthX=(2.0e-3, 1.0e-3))  # N given and checked
```

`ThinCrabCavitySpec{2,Float32}(...)` or `numeric_type=Float32` is the
`Float32` cavity. The flexible form `ElementSpec{:thin_crab_cavity}(; ...)`
never infers: `N` is required there.

An element kind's flag parameter (`bend_fringe`, `kill_ent_fringe`,
`kill_exi_fringe`, `curved`, `is_damping`, `is_excitation`,
`cavity_totalpath`: every parameter whose schema type is `Bool` or
`Union{Nothing, Bool}`) takes `true` or `false` (`nothing` where the type
admits it). Anything else, the numbers 0 and 1 included (plan step 6, the
owner's answer 5 of 2026-12-07; until then a 0 or 1 read as the `Bool` while
the snapshot writer refused it), is refused by name, the flag and the value
written out, on every route that writes a flag: the friendly, typed, flexible
and class forms, `spec.k = v`, `set_param!`, a placement override,
`with_overrides` and the snapshot reader. A flag on a knob expression is read
where the knob resolves: a resolved 0 or 1 is `false` or `true` (a knob is
numeric; the MAD-X translator's live `kill_exi_fringe` relies on it), any
other value refused by name.

For `LumpedRadSpec` and `ElementSpec{:lumped_radiation}`, choose a
`tracking_method` type or instance from `supported_tracking_methods(LumpedRadSpec)`.
Omitting the keyword or storing `nothing` selects `Radiation6DMap()`.
An explicit second argument to `compile_runtime` must be a supported
type or instance. Construction and placement overrides check the
method before claiming an `rng_id`. Only the friendly constructor
assigns a fresh stream for `rng_id = 0`.

The linear-optics consumers take a `LinearOptics` point in place of their
flat `beta, alpha, zeta, eta, R` keywords, the recommended spelling (design
D15); one form or the other, never both:

```julia
ip   = LinearOptics(; beta=(0.8, 0.072, 90.9), mu=(0.0, 0.0, 0.0), frame=:IR6)
sext = LinearOptics(; beta=(1.0, 1000.0, 90.9), mu=(-pi, -1.5pi, 0.0), frame=:IR6)
Linear6DSpec(ip, sext)                                   # transfer, dmu = sext.mu .- ip.mu
Linear6DSpec(ip, advance_phase(ip, 2pi .* (0.228, 0.210, -0.01)))   # one-turn map
ChromaticityKickSpec(; xi=(2.0, 2.0), optics=ip)
LumpedRadSpec(; damping_turns=(4e3, 4e3, 2e3), optics=ip, emit=(11.28e-9, 1.0e-9, 39.6e-6))   # equilibrium emittances
GaussianStrongBeamSpec(; charge=-1.0, npart=1.7203e11, optics=LinearOptics(; beta=(0.45, 0.056, 1.0)),
                       sigma=(95e-6, 8.5e-6), ns=7, sigz=0.7e-2)   # the strong beam as one element, its kick and
                                                   # luminosity scales derived from the tracked Beam (S8); ns=1 is the 4D kick
offset_slices!(gsb, Dict(:dim => :x, :coef => 2e-4, :frequency => 394e6))   # the user's slice offsets, in place (:add)
gsb2 = offset_slices(gsb, z -> (0.0, 0.0, 1e-5 * z, 0.0); mode=:replace)   # on a copy; the bunch's own tilt (a point's zeta) stays
XYCouplingSpec(ip.twiss); MomentumDispersionSpec(ip.dispersion); CrabDispersionSpec(ip.dispersion)
```

Conventions, stated in each kind's `element_help`: `Linear6DSpec`'s `R1`/`R2`
are the Edwards-Teng coupling BLOCK `C = adj(R)/sqrt(1 + det R)` (with
`form1`/`form2` selecting the Edwards-Teng form), while `XYCouplingSpec`,
`Beam`, `ChromaticityKickSpec` and `LumpedRadSpec` take the matrix `R =
(r1, r2, r3, r4)` itself; the object converts. `ChromaticityKickSpec` and
`LumpedRadSpec` store the point's form (`form`, 1 or 2) and couple in it, form 2
reaching them only through the point (D11);
`GaussianStrongBeamSpec(; optics)` consumes a dispersive point at the slice
level (with `sigz` and `sigma_delta`, design `design/strong_beam_element.md`
S2); the Gaussian's per-slice kernel is transverse and refuses one
(`ThinStrongBeamSpec`, which built that kernel alone, was removed in the API
cleanup, owner decision 6 of 2026-12-05, and is refused by name with
`GaussianStrongBeamSpec(...; ns = 1)` as the replacement; the kernel kind
`:thin_strong_beam` stays only as the Gaussian's stored `thin` and a standalone
one in a line or a task is refused by name).


**Choosing a Gaussian field.** All three constructors accept
`field_evaluator=:standard` (the default) or `:quadrature`. Both run on CPU and
CUDA with Float32 or Float64. The standard Float64 method integrates
the core of nearly round beams directly and uses a scaled tail expansion
when the covariance response would lose digits. For flat beams it keeps
the Bassetti-Erskine calculation. Quadrature uses a smooth, adaptive
16-node rule at all aspect ratios. Extra panels can make it much slower
on flat beams and tails, and Float32 covariance errors can be larger.
BigFloat references resolve to `:standard`. See the
[derivation](theory/near_round_bassetti_erskine_switch.md#13-float64-standard-field)
and [CPU and CUDA measurements](history/audit_gaussian_standard_2026_12_29.md).

When `thin` is a compiled kernel, a live lens borrows it. Later changes
to the caller's scale or orbit remain visible across windows. The lens
owns its slice data and luminosity. A conditional covariance creates a
private kernel for the new distribution. The compiled kernel already
carries both scales. Supplying a second scale through an override or
a later edit is an error.

Each lens binds one evaluator per window. A task action before the
first tracked turn can select the evaluator when a reference program
recompiles the line. The execution audit and artifact record that
binding. To change it after tracking starts, start another window.
An in-window recompile that would change it stops before that turn.

```julia
lens = GaussianStrongBeamSpec(; ns=1, beta=(1.,1.), sigma=(0.00201,0.002),
                               kbb=1e-4, field_evaluator=:quadrature)
soft = GaussianPoissonSolver(; field_evaluator=:quadrature)
hybrid = GaussianPICPoissonSolver(; field_evaluator=:quadrature)
element_help(:gaussian_strong_beam)
solver_help(hybrid)
solver_configuration(soft).field_evaluator
```

For Gaussian PIC this selects only the analytic add-back. A degenerate
slice taking the ordinary PIC path has no analytic contribution.
`configuration_report(task, beam)` lists the weak lenses in order in
`gaussian_fields`. The two-beam report includes the lenses of each line
and the collision choices under `solvers`. The number of panels depends
on the live coordinates and moments.

The two cavities take a reference particle (the one the beam is built on) in
place of their flat reference keywords, on either route and in the typed and `harmon` forms, the
recommended spelling since the reference batch (design D12; record
`docs/history/machine_description_reference_2026_11_25.md`); the flat keywords
remain accepted on their own and store the same numbers bit for bit:

```julia
ref = ReferenceParticle(; charge = 1, mc2 = PMASS_EV, E0 = 275e9)
ThinRFCavitySpec(400.8e6; voltage = 12e6, reference = ref)              # in place of e0, mc2, charge
ThinRFCavitySpec(400.8e6; strength = 12e6 / 275e9, reference = ref)     # in place of gamma0 (and its particle)
ThinAcceleratingCavitySpec(1.3e9; voltage = 25e6, reference = ref)      # the ENTRY reference
```

Since API migration stage 6 (ruling 36 of
`docs/design/api_reference_and_task_interfaces.md`) the voltage route STORES
its physical inputs as given, `voltage`, `e0`, `mc2` and `charge` (the
reference's `E0`, `mc2` and `charge` with `reference = ref`), and the compile
derives `strength`, `beta0` and `gamma0` from them by the construction fold's
arithmetic (`reference_beta_gamma`, `rf_strength`, in the inputs' own
precision, rounded to the element's type), so the compiled cavity is bit for
bit the strength-built element's; the strength route stores `strength` and
`gamma0`, with `reference = ref` also the reference's particle, `mc2` and
`charge`, beside `gamma0` (the owner's answer 11 of 2026-12-08: read by no
number of the map, only by the beam check's species half below; `mc2`,
and `charge` default 1, given directly beside `strength` and `gamma0` are read
as that stored form, which a snapshot or the class form hands back, and are
documented as the stored form only, `reference = ref` being the spelling to
write: the owner's answer 9 of 2026-12-08 at plan step 9's interview),
and `reference` itself is never stored. Since the API cleanup (owner
decisions 4 and 6, 2026-12-05) a thin cavity takes ONE reference input,
`gamma0` beside `strength` or the energy beside `voltage` (or `reference`),
and derives `beta0` from it at compile (the compiled cavity keeps both); the
`beta0` plus `gamma0` spelling and `beta0` alone are refused by name with the
replacement on every route (the constructors, the flexible form, an
assignment or placement override, the snapshot reader), and `gamma0 >= 1` is
the one check on the reference, a knob-given energy below the rest energy
refused by name at compile. A `voltage` given
ALONE, with none of `e0`, `mc2`, `charge`, `gamma0` or `reference`,
is the PHYSICAL-INPUT form (ruling 42): its reference is the executing
beam's current reference under `execute!(task, beam)` (each beam's own in a
strong-strong task) or the compile context `compile_runtime(spec; reference =
ref)`, refused by name without either; a cavity that declares its own
reference refuses that keyword, `charge` beside the bare `voltage` is refused
by name, and a knob-given context is refused (the executing beam resolves
knobs, the keyword takes a numeric reference). Any of `gamma0`,
`e0`, `mc2`, `charge` given beside `reference`, whatever its value, is refused
by name, as is a `reference` that is not a `ReferenceParticle`; the flat
voltage route keeps `charge = 1` as its default (stored), `e0` given on the
strength route (no `voltage`) is refused by name rather than ignored, as are
the strength route's `mc2` or `charge` without `gamma0` and `charge` without
`mc2`, and the flat keywords are read by presence, so an explicit
`nothing` is refused by name too. A `nothing` on one of these keys (or on a
PTC cavity's `gamma0`) reads three ways, the split the owner kept (answer 6 of
2026-12-07), stated in each key's `parameter_schema` meaning and each cavity
constructor's help: stored where the spec holds no value (the flexible form
`ElementSpec{kind}(; ...)`, a snapshot's `{ nothing = true }`, a placement
override on a spec and a placement without the key) it reads as absent, the schema's
documented default, the form without the key (plan step 5b's review, lead
R1-3: it passed every door and died at compile with an unnamed `MethodError`);
written over a value the spec stores (`spec.k = nothing`, `set_param!`,
`entry.k = nothing`, `with_overrides`, a snapshot's member override) or a
value the placement's own override declares (`entry.k = nothing`,
`with_overrides`; plan step 6, review lead R2-4) it is refused by name, since
it would move a declared cavity to the executing beam's reference without a
word (lead R1-14); given as the constructor keyword it is
refused by name. The same rule holds at every override door
(plan step 4): a reference key the cavity's stored route never reads --
`e0` or `voltage` on a strength-built cavity (or its `mc2`/`charge` without
`gamma0`, `charge` without `mc2`), `gamma0` or
`strength` on a voltage-built one, `mc2` or `charge` on the physical-input form
without `e0` -- given by `spec.k = v`, `entry.k = v`, `with_overrides` or a
snapshot's member override is refused there, naming the placement, rather than
at compile; `with_overrides` judges one call's table together (`e0` with
`mc2` on the physical-input form is the voltage route), and a hand-built
`LineEntry` is judged at its constructor (plan step 5b). `construction_help` and
`element_help` of both kinds name the keyword. The class form takes
`reference` too: `ThinRFCavitySpec(template; name, reference = ref)` replaces
the template's stored reference keys (`gamma0`, or `e0`, `mc2` and `charge`)
with the reference's, as `angle` resets a bend's `h` and `b0` (plan step 5b;
it was refused, "`gamma0` was given beside `reference`", a key the caller had
not given); `reference = nothing`, the constructors' "no reference given",
keeps them (plan step 5b's review, lead R1-9). The PTC finite-length cavities (`RFCavitySpec`, `CrabCavitySpec`)
follow the same rule with `gamma0` their one reference input: given, or
`reference = ref`, or neither, their physical-input form (plan step 5b), whose
`gamma0` is the executing beam's current reference's at compile (or
`compile_runtime(spec; reference = ref)`'s), refused by name with none in
scope and downstream of a
`ThinAcceleratingCavitySpec` without a reference program. A declared PTC `gamma0` is a link of the
line's reference chain as a thin ring cavity's is (plan step 6, the owner's
answer 7 of 2026-12-07; until then neither check saw these kinds): downstream
of an accelerating cavity, or beside another cavity declaring another
reference, it is refused by name unless it matches the local reference (the
message writes the matching `gamma0`), and beside a `reference_program` it must be
a knob expression reading the ramp's knob (`reference = ref`, `ref` the ramp's
reference), a plain number or another knob's expression refused by name; the
kinds both checks walk are derived from the registry (every kind storing a
`gamma0` reference key). Since plan step 7 (the owner's answer 12 of
2026-12-07) the PTC cavities have the thin ring cavity's VOLTAGE route:
`RFCavitySpec(; frequency, voltage, reference = ref)` (or flat `e0`, `mc2`,
`charge`; `voltage` alone the physical-input form) and
`CrabCavitySpec(; frequency, voltageX, voltageY, reference = ref)` store the
physical inputs, and the compile derives the strengths
`charge * V / (beta0 * e0)` and the pair by the thin cavity's functions (at a
fixed reference bit for bit the strength route built from the same numbers);
under `reference_program` the host refreshes the physical voltage route at each
turn's energy, including the finite cavities. A plain
`strength` (`strengthX`, `strengthY`) given there, zero included, is refused
by name with that remedy, as the thin ring cavity refuses it (plan step 8; a
strength not given, the PTC kinds' `nothing` default, is the zero kick); a
knob expression reading the ramp's knob is accepted. The reference chain of a
task's line (successive cavities' declared pairs must compose) is validated
on the COMPILED cavities since stage 6, so knob-built cavities compose (until
then two knob-built ring cavities were refused with the eager-conversion
error), and the snapshot writes the voltage route's inputs, re-read at the
file's precision (a typed `Float32` cavity's `Float64` inputs come back as
`Float64` and compile the same element). Since plan step 8 the executing
beam is the chain's entry link: under `execute!(task, beam)` (either task
kind, each strong-strong beam against its own line) the first cavity that
declares a reference must declare the beam's Lorentz factor (the chain's
tolerance, 1e-10 plus four units of roundoff of the cavity's type, relative)
and every cavity that declares a particle (a stored `mc2` and `charge`: the
voltage route's, or the strength route's beside `gamma0`, which `reference =
ref` stores since the owner's answer 11 of 2026-12-08) the beam's species;
otherwise the compile refuses it by name, with both references and the
remedies (`reference = beam.reference`, or the physical-input form). A
strength-route cavity given a bare `gamma0` names an energy and no particle,
so it is held to the beam's Lorentz factor only: a cavity declaring `gamma0 =
293.1` (275 GeV protons) accepts an electron beam of that gamma, the
documented gap of that spelling; give `reference = ref` to have the species
checked. Under a `reference_program` the ramp's own checks speak
first (the beam against the program's first-turn reference, each cavity's
reference key reading the ramp's knob, the knob against the program); then,
every turn, each declaration must match the beam species and the preceding
exit energy. The first cavity must match the entrance energy. Each later
one must account for all upstream accelerating stations. The rounding allowed is that of the narrower of the precisions the
two references were given in (a cavity's `Float32` inputs: 4 `eps(Float32)`).
A bare representation or a
coordinate-only beam has no reference and no such check.

For the element development pattern, use Julia help:

```julia
?ElementSpec
?@element_spec
?ParamMeta
?ElementMeta
```

## Build And Execute Tracking Workflows

Use Julia help:

```julia
?TrackingTask
?StrongStrongTask
?CPUThreadsExecutionPolicy
?MultiProcessExecutionPolicy      # threads, ranks, and shard = :chunk_aligned | :balanced (the rank-count rule)
?CUDAExecutionPolicy
?CUDALaunchConfig
?AbstractLineSegments             # segments = :auto | MaxSegment(...) | SegmentCuts(...) | SubLines(...)
?MaxSegment
?SegmentCuts
?SubLines
?CUDAPICLaunchConfig
?policy_option_schema
?cuda_pic_launch_option_schema
?configuration_report
?ExecutionAudit
?with_execution_audit
?execution_receipts
?validate_configuration_metadata
?StrongStrongDiagnostics
?DiagnosticsOptionMeta
?diagnostics_option_schema
?diagnostics_help
?turn_timings
?run_communicator
?max_turn_timings
?tracking_task_option_schema
?pic_phase_timings
?diagnostic_summary
?StrongStrongCollision
?GaussianPoissonSolver
?PICPoissonSolver
?SpectralPoissonSolver
?GaussianPICPoissonSolver
?SolverOptionMeta
?solver_option_schema
?solver_configuration
?solver_help
?LongitudinalSlicing
?longitudinal_slices
?AbstractPoissonSolver
?execute!
?TrackingContext
?ScheduledObserver
?ScheduledAction
?TurnProgram
?synchronous_phase_program
?EveryNSteps
?AtTurns
?schedule_option_schema
?observer_option_schema
?action_option_schema
?Moment
?MomentObserver
?MomentOutput
?column_names
?name
?symbol
?RunArtifact
?run_artifact_option_schema
?save_run_artifact
?TaskOutput
```

`TrackingTask` takes a tuple or vector of elements, a `BeamLine` or a
`Lattice`; `StrongStrongTask` takes two of the same, one per beam (the same
line or lattice twice included); every form compiles the runtime the tuple
spelling compiles (see "Describe A Lattice"). A task built from a lattice
resolves that lattice's attached beam (`lattice.beam`, `nothing` unless one is
attached) when `execute!` is given none (API migration stage 5):
`execute!(task)` or `execute!(task, nothing)` tracks the attachment in place,
`execute!(task, beam)` tracks `beam` for that call without touching it, and a
`StrongStrongTask` resolves each of its two ordered slots the same way
(`execute!(task, nothing, beam2)`; `execute!(task, beam1)` is
`execute!(task, beam1, nothing)`, never a copy of `beam1`). A missing default,
one `Beam` in both slots and two beams sharing coordinate storage (views of
one buffer included) are refused by name before anything moves; one
process-wide admission refuses an `execute!` whose coordinates another
`execute!` in progress is tracking (tasks built on one lattice share its
attachment), and replacing an attachment while a call that resolved it runs.
The attachment is run state: `==`, `hash` and every snapshot exclude it, and a
lattice read back or derived with `with_overrides` starts with `nothing`. A
machine's lattices are selected by name, `TrackingTask(machine[:HSR]; machine
= machine)` and `StrongStrongTask(machine[:ESR], machine[:HSR]; machine =
machine)`, the `machine` option keeping the machine as the task's provenance
(the snapshot its run artifact embeds, the saved data its run checks read; it
never selects); `TrackingTask(machine)`, `StrongStrongTask(machine)`,
`StrongStrongTask(machine, :A, :B)` and a one-lattice `Machine` given as a
`StrongStrongTask` line, the Machine-taking spellings stage 5 deprecated, were
removed in API migration stage 7: a `Machine` where a line is expected is
refused by name with both replacements, nothing built, no warning.
`configuration_report(task)` reports the beams `execute!(task)` would track:
it resolves the default beams through the one helper `execute!` uses, with the
same refusals in the same text, and equals `configuration_report(task, beam)`
(a `TrackingTask`; `configuration_report(task, beam.rep)` is the same report)
or `configuration_report(task, beam1, beam2)` (a `StrongStrongTask`) of the
resolved beams (owner decision 9b, 2026-12-05).
Removed in the API cleanup (owner decision 6, 2026-12-05) and refused by name
with the replacement written out, nothing built, no warning: the `TrackingTask`
keywords `actions` and `observers` (give every task-level hook through
`hooks = (...)`), `GPUExecutionPolicy(...)` (use `CUDAExecutionPolicy(device =
..., launch = CUDALaunchConfig(threads = ..., blocks = ...))`), and the
backend-tag and positional-policy `track!` (use `track!(rep, elems, turns;
policy = ..., context = ...)`).

**Custom observer bindings.** A programmed `TrackingTask` can recompile
the line after a static knob moves. Use
`Octopus.prepare_observer!(observer, runtime_elems)` to replace handles
to compiled elements. This method can run repeatedly. Keep collected
rows intact. Use the form with `schedule, turns, first_turn` for
once-per-window initialization and call the two-argument method there
if your observer keeps handles. An in-line binding sees the elements
preceding the observer. A task-level binding sees the complete line.

The counter RNG draws `Float32` and `Float64`. Lumped radiation with
excitation draws in the beam precision. Both task kinds and `track!`
refuse an unsupported draw type before the first element. Damping alone
requires no draw. Turn noise draws Float64 on the host before the realiser
converts the field to its element type.

Runnable examples live in `examples/` and are self-documenting at the top of
each source file. They are clean precedents with a small top-of-file `config`
block; the matching configurable developer harnesses (driven by `OCTOPUS_*`
environment variables) live in `test/examples/`.

A task's outputs land in ONE run artifact — an HDF5 file the task carries
(`artifact = RunArtifact(path)` or `artifact = path` on `TrackingTask` and
`StrongStrongTask`; see `run_artifact_option_schema()` for all options and the
design note `docs/design/run_artifact.md`). Probes are
named views into it: `MomentObserver(; name = ...)`,
`CoordinateSnapshotObserver(; name = ...)`, `BPMObserver(...; artifact =
true)`. Common access pattern:

Use `?MomentObserver`, `?Moment`, `?MomentOutput`, `?column_names`,
`?name`, `?symbol`, `?RunArtifact`, and `?TaskOutput` for the complete
output API docstrings. This section is the quick entry point.

```julia
observer = MomentObserver(; name = "proton",
    orders = 1:2,
    extra = (Moment(; pz=4),),
    exclude = (Moment(; z=2),),
)
# ... place it in the line, run the task with artifact = "result/pic_hcc.h5"

moments = MomentOutput("result/pic_hcc.h5"; name = "proton")
data = read(moments)               # column 1 is turn
turns = read(moments, :turn)        # same values as data[:, 1]
mx = read(moments, Moment(; x=1))
sxpx = read(moments, :m110000)
first_second = read(moments; orders = 1:2)
names = column_names(moments)

out = TaskOutput("result/pic_hcc.h5")
read(out)                                 # recursive contents: columns/rows/s(/path) per group
read(out, :luminosity; name = "ip")       # one collision's (turn, value, s); s = (beam_1 = ..., beam_2 = ...)
read(out, :luminosity; name = "GSB")      # a weak-strong channel, by its strong-beam element's name; s its centre
read(out, :moments; name = "proton").path # a line-placed probe's provenance, e.g. "RING/ARC1/proton"
read(out, :moments; name = "proton", column = Moment(; x = 1))
read(out, :moments; name = "proton", orders = 1:2)   # selection, MomentObserver rules
read(out, :bpm; name = "BPM_07", column = :x)
read(out, :snapshot; name = "inj", turn = 100)
read(out, :snapshot; name = "inj", particle_id = 7)   # one particle's rows across the fired blocks
read(out, :losses)                        # rows + apertures + summary
read(out, :execution)                     # per-execute! ledger
read(out, :machine)                       # the embedded machine snapshot's TOML text (D14; slot = n for one row)
read_machine(out)                         # the Machine rebuilt from it, bulk tables included
read(out, :all)                           # everything, nested by kind
```

The same artifact can live in process memory instead of on disk
(`storage = :memory`, 2026-11-03; `?RunArtifact`, "In memory", and
`?save_run_artifact`): nothing is written, not even the sidecar lock, until
the explicit save, the path given beside the keyword keeps its meanings as
label, append source and default save target, and the artifact object itself
is the reader's handle:

```julia
art = RunArtifact("result/pic_hcc.h5"; storage = :memory)   # or RunArtifact(; storage = :memory)
# ... run the task with artifact = art
read(TaskOutput(art), :moments; name = "proton")   # the live image, during or after the run
read(MomentOutput(art; name = "proton"))
save_run_artifact(art)                             # the image to result/pic_hcc.h5, byte for byte
save_run_artifact(art, "elsewhere.h5")             # or to another path
```

A save called while the run is live -- from an observer, a hook or other
code -- is complete up to its turn (plan step 9, owner decision 17 of
2026-12-05): it first flushes every producer that batches rows under
`capacity` (the luminosity channels, the turn-value series, the moment
observers' and the artifact-mode BPMs' rows), each through its own flush so
its cursor moves with it, and stamps the ledger's `current_turn`; the run's
own rows and its finished artifact are those of a run without the save.
Before, a mid-run save held the flushed rows only. What the window writes at
its end is not in such a save: `/losses` (a first window's checkpoint has no
`/losses` group however many particles were lost by then, and a continued
window's checkpoint holds the previous window's losses until the window
ends), the window's `/pic_mesh_cells` rows, and a phase-space reset trial
ending at the save's own turn; the window's `/beam_references` row is there
with `completed = 0`.

Since the same step a weak-strong luminosity channel is labelled by its
strong-beam element's own `name` (`<name>[k]` for the k-th of several sharing
one; the positional `strong_beam_<i>` for an element without a name, with one
that cannot be an HDF5 group name -- empty, `"."`, or containing `/` -- or
with a name of the form `strong_beam_<j>` on any channel but the j-th; labels
that still clash make every channel positional, with one warning per task; a
file written with the positional labels is continued under them, with one
`@info` naming the mapping), and the `:tracking_output` receipt's `channels`
lists the labels applied (`nothing` on a rank other than 0 under the
multi-process policy: only rank 0 opens the file that decides them). Each
luminosity channel carries its arc position (`s`: the weak-strong strong-beam
element's centre; `s = (beam_1, beam_2)`: the strong-strong collision marker
in each line; a runtime object in the task's line -- a `compile_runtime` result --
advances the arc by its own design length, as its spec would; `nothing` on an
older file, and for an element behind a runtime object of a type that defines
no length, one defined outside Octopus), and a line-placed probe its provenance `path` beside `s` (the
enclosing lines from the root down ending in its own `name`, `RING/ARC1[2]/IP6`
for a probe in the second `ARC1`; `nothing` for a task hook, which also deletes
the `s` and `path` an earlier window's placement of the probe stamped; a probe
behind a runtime object with no length carries no `s`). A thin RF cavity spec
or a recording aperture (an aperture whose `/losses` rows the artifact writes,
with its `aperture_s`) behind such an object is refused by name when the task
compiles, before anything runs. `path` is the probe protocol's attribute, so a
probe's own `attrs` may not use the name. A channel continued by the other
task kind carries that kind's position only.

Moment names are canonical strings such as `m100000`; if any exponent is
multi-digit, separator form is used, such as `m10_0_0_0_0_0`. The execution
ledger records start turn, planned window, current turn and elapsed wall
time per `execute!`, updated at every flush — live progress from one file —
and, since 2026-10-16, the global stochastic seed and counter-RNG method
name in force when each `execute!` began (`rng_seed`, `rng_method`; a
`set_global_rng!` between two windows is on record row by row). A continued
(`append = true`) file written before those columns existed is refused by
name rather than padded; reading it stays possible, the missing columns
read as `nothing`. Since 2026-11-25 (the machine description, design D14) the
row also carries `machine_sha256`, the SHA-256 digest of the TOML snapshot of
the machine the task was built from (`""` for a task built from tuples,
`"disabled"` under `machine_snapshot = false`; `nothing` on an older file);
since 2026-11-26 (R9 of the follow-ups note) the text itself is stored once
per distinct digest under `/machine_snapshots` instead of in every row, with
the snapshot's bulk tables under `/machine_tables`; `read(out, :machine)` and
`read_machine(out)` read them from either layout (see "Describe A Lattice",
"Snapshot A Machine"). A continuation is validated before anything is written
(2026-10-19): every by-name refusal of the prepare leaves the file
byte-identical, a refused probe bind leaves every group's rows and cursor as
found, and the replay rule -- rows at or beyond the window's first turn
dropped per group, `/losses` included -- is applied once every bind is in.
`read(out, :losses)` on a continued file therefore spans every window the
file holds (rows and `aperture_counts` under the replay rule), while its
`summary` is the last `execute!`'s beam.

One `execute!` holds its artifact exclusively across processes (2026-10-16):
while it runs, the sidecar lock `<path>.lock` holds one line naming the
host, the process id, the time and the task kind, and a second Octopus
writer on the path — from any process or host, with either `append` — is
refused with that line, what is known of its holder and the remedy; when
the holder is this very process (another `RunArtifact` object on the same
path whose `execute!` is still running or that was prepared and not
finalized), the refusal says so and to finish or close that artifact, not
to stop the holder. Since plan step 9 (owner decision 21,
`docs/design/run_artifact.md`) the line also carries the holder's process
start time, the kernel's boot id, the scheduler's job id, its heartbeat
period and its pid namespace, and a lock outlives its holder less often: a
holder cancelled by SIGTERM (`kill`, `timeout`, `scancel`, a wall-time
limit) releases it from an `atexit` hook as `<path>.lock.cancelled` (its
line, then `ended=... exit_code=...`), which the next writer records and
deletes; a lock whose holder is confirmed gone on this host — in this
process's pid namespace its pid not running or running with another start
time, or started before the machine's last boot — is taken over by the next
writer with a warning naming the old line. A pid names a process only in
its pid namespace, so a lock written in another one (a container on the
same host), one of the same host name with another boot id whose holder
started after this boot (another machine of that name), and one whose pid
exists but is hidden from you (`/proc` mounted with `hidepid`) are never
taken over: they are refused with that evidence, and removing them is
yours. A lock from another host is refreshed by a small watcher process
every 60 s while its holder lives, and one not refreshed for ten minutes is
reported in the refusal as probably stale, with its host, job, pid and the
heartbeat's age — removing it stays your decision, as does removing a lock
whose line is an older writer's (no start time or boot id).

File-backed runs use one heartbeat watcher by default on CPU, CUDA and
MPI. Only rank zero starts it for a divided run. Use
`RunArtifact(path; heartbeat=false)` to disable refresh, for example if
the MPI fabric restricts child processes. The writer still holds its
exclusive lock. Other hosts cannot judge its age. The
`:run_artifact_output` receipt records the request as `heartbeat` and
the period on the actual lock as `heartbeat_seconds`. Zero means no
watcher. A rank without a lock records `nothing`. Memory artifacts and
brief save locks never start watchers.

`save_run_artifact` on a divided memory artifact writes on rank zero
only, both during tracking and after it. Other ranks return `nothing`.
It is a local call. If a save fails, the caller must share the writer's
outcome before the next collective. Read the live image on rank zero
or open the saved path after the writer finishes.

Under `MultiProcessExecutionPolicy` the artifact's preparation
is one decision for every rank: rank 0 takes the lock and judges the file,
and its refusal (the lock's, a continued file's) is raised on every rank,
of the same type with the same message, so a caller that catches it leaves
no rank waiting. A writer that
records a cancelled release or a takeover says so in its
`:run_artifact_output` receipt (`lock_event`) and in the artifact's
`/lock_events` table (`read(out, :lock_events)`: the window's `slot`,
`event`, the old `line`, `found`), created only when an event occurs; in a
file without one the same read returns the table with no row.
Reading does not take the lock: `TaskOutput`, `turn_value_provenance`
and `MomentOutput` read a file another process is writing as of its last
flush, say so once per writer with an `@info` naming the lock's line (rows
valid through each group's `rows_valid_through_turn` cursor and the ledger's
`current_turn`), and retry a failed open of an existing HDF5 file once;
beside a lock whose writer is not live (gone here, probably stale elsewhere,
cancelled) they say that instead, and whatever the lock, a path that does
not exist or is not an HDF5 file gets the open's own error unchanged (audit
F-60). The lock is
advisory and for Octopus writers; HDF5 itself does not honour it. Every reader applies that cursor (2026-10-19):
the cursor is the row index the writer owns (`rows_valid`, with
`rows_valid_through_turn` its turn), rows beyond it are a torn tail from an
interrupted write and are not returned, `read(moments, :record_count)`
counts the rows a read returns, and the table of contents `read(out)`
reports `rows` beside `rows_on_disk` for every named group. A file written
before the row cursor existed reads whole, with a warning naming the group,
and is refused by name under `append = true` (use a new path or
`append = false`).

What a run's artifact RESOLVED is on record (2026-10-16): under
`with_execution_audit`, `prepare_run_artifact!` records one
`:run_artifact_output` receipt per `execute!` with `task`, `artifact` (the
path), `append` beside `continued` (an existing file continued, or created
fresh), `capacity`, `record_turn_values` beside `recording` (recorders
built: the switch on and a modulated element in the line) and `execution`
(the ledger row); the task records its own output receipt beside it --
`:tracking_output` (`artifact`, `channels`, `loss_report`) or
`:strong_strong_output` (`artifact`, `channels`, `loss_report`) -- after the artifact is
prepared, so a refused prepare leaves none; the `TrackingTask` records its
receipt after every refusal that can stop the run before its first turn (the
observers' prepare, the fused-route refusal), beside its two per-run
receipts. Since API migration stage 6 (ruling 41) every artifact also holds
`/beam_references`, one row per `execute!` and beam -- the ledger `slot`,
the `beam` (1, or 1 and 2 for a strong-strong task), the `source` of the
reference's motion (`"beam"`: fixed; `"ramp"`; `"accelerating"`; `"none"`: a
coordinate-only beam), `completed` (1 once the window ended, 0 for a window
that failed after its prepare), the reference-program `profile`, the design
reference the task's machine
saves for its lattice, the beam's initial (window-start) reference, its
current (window-end) reference and its construction reference, each as
`<name>_present`, `_charge`, `_mc2`, `_key`, `_value` -- read with
`read(out, :beam_references)` (a NamedTuple of columns, the rows the group's
`rows_valid` cursor blesses, so a crash never shows a torn row) and listed by
`read(out)`; the `:beam_references` receipt (the same fields, `source` a
Symbol and each reference a `(charge, mc2, key, value)` tuple or `nothing`)
is recorded only when the reference can move (a ramp or an accelerating
line), so fixed-reference runs record what they recorded before.
The profile is `"boundary"` for an external step, `"per_cavity"` for a
programmed ring with local accelerating stations, and `"none"` without a
program. It describes the prepared plan for that beam even when the window
fails. Earlier rows without this field read as `"unknown"` and keep that
value on continuation.

`read(out, :gaussian_fields)` lists the Gaussian field bindings for
each execution `slot`, with `beam`, `label`, `source`, `requested` and
`actual`. Each weak lens contributes a row. A collision contributes a
row for each beam. The strings name the request and the evaluator bound
to analytic kicks in that window. A window with no usable Gaussian
reference can bind an evaluator without taking any analytic kicks.
Older artifacts return empty columns. Continuing a file with
`append=true` retains earlier slots. The corresponding execution
receipt is `:gaussian_field`.

Every artifact also holds `/beam_recipes`, with one row per beam at each
`execute!`'s start. Each row records the `slot`, `beam`, first `turn` and
`source = "window"`, and names its recipe by `recipe_sha256`; the codec text is stored once per digest under
`/beam_recipe_texts/<sha256>` (not a product kind; the table of contents maps
digest to bytes). `read(out, :beam_recipes)` returns the columns with the
decoded `BeamRecipe`s in `recipe`, so `Beam(read(out, :beam_recipes).recipe[1],
policy)` rebuilds the tracked beam's initial coordinates; a file written
before the product reads as the empty table and gains it at its next window.
A recipe text this process cannot decode (a coordinate type from a package
not loaded) is refused by name by `read(out, :beam_recipes)`, the text's path
and the remedy in the message, while `read(out, :all)` warns and reads that
row's `recipe` as `nothing` (review lead R1-3 of plan step 9 (c)).
A strong-strong artifact whose collision settles PIC meshes (a
`PICPoissonSolver` or `GaussianPICPoissonSolver`, CPU or CUDA) also holds
`/pic_mesh_cells` since plan step 7 (the owner's answer 14 of 2026-12-07): one
row per `execute!`, collision label and direction (since plan step 8, the
owner's answer 5 of 2026-12-08), written at the window's end from what
the solves actually ran on -- the ledger `slot`, `label`, `source_beam` (the
direction: 1 for the meshes solved from beam 1's charge, which kick beam 2; 2
for the reverse; a direction's mesh covers its source slice drifted across the
partner slice's extent, or the whole partner beam's on `:source_slice`, so the
two rows differ for beams of different length or divergence -- a short beam
meeting a long one with a strong hourglass solves on cells 2 to 4 times the
long beam's -- and only by the drift between the directions' planes for a
symmetric pair), `solves` (meshes
settled in that direction: per slice pair on `:slice_pair` and `:source_slice`,
per node on `:node`; the undivided run's counts at every rank
count: under MPI each mesh is counted once, by its owner rank on the
slice-aligned route and by rank 0 on the per-pair routes, where every rank
settles it), `cached_solves` (those the cross-turn Green cache
decided; 0 with `green_cache = false`), the mean requested and effective
source-mesh cells `requested_cell_x`/`_y` and `effective_cell_x`/`_y`
(`width/(nx-1)`, `height/(ny-1)`, metres) and the effective-over-requested
cell ratio per axis as `ratio_x_min`/`_mean`/`_max`, `ratio_y_*` (1 exactly
where no cache grew the mesh; about 1.25 for a fresh entry at the default
`green_cache_growth = 0.25`, between 1 and `1/green_cache_min_ratio` for a
held one). Read with `read(out, :pic_mesh_cells)` (a NamedTuple of columns,
the cursor-blessed rows) and listed by `read(out)`; a solver without a mesh
writes no row and a crashed window none. A file written before the
`source_beam` column (plan step 7) reads with `source_beam = 0` on its rows
(both directions merged, as they were recorded), and `RunArtifact(path;
append = true)` on such a file adds the column, 0 on its old rows, before its
new rows (1 and 2). For CPU slice pairs, each rank adds the six
quantities used for the means in collision order within each turn.
Changing the order in which workers finish therefore leaves the sums
unchanged for identical meshes. Different MPI rank counts can still
group the additions differently.
Both task option schemas describe the configuration owned by the task,
including `artifact` and `loss_report`. The line or pair of lines is positional.
For `TrackingTask`, hooks, contracts and analyses are structural inputs.
Both tasks delegate execution settings to their policy. `StrongStrongTask`
also delegates solver selection and diagnostics, including the direct
`record_turn_times` spelling. Retired keywords only issue migration errors.
`validate_configuration_metadata()` compares both schemas with the named
keywords of their accepting builders and checks the exceptions too.

`configuration_report(task, rep)`
(`configuration_report(task, beam1, beam2)` for a strong-strong task)
carries an `output` entry pair whose artifact entry is `:unresolved` while
`append` or `record_turn_values` is requested (both are decided at
prepare) and names the receipt field that carries the answer. The probes'
`:observer_output` receipts carry the fields their `observer_option_schema`
names (`name`, `moments`, `npart` beside `captured`, `artifact`, the
artifact's `capacity`). The turn-value reader checks the version, labels,
placement and source records, ledger and row cursor before returning a
window. A torn group blocks continuation. A complete header with a shorter
recorded series gives the complete rows with a warning. Appending to an
existing file outside the HDF5 format is refused by name too.

Developer-facing numerical checks live in `validation/`. They may use internal
helpers and should not be treated as public API examples.
For the physics/method theory behind the beam-beam solvers (longitudinal-kick
formulas and virtual-drift conventions, the weak-strong source model, and the
spectral and Gaussian-subtracted PIC solvers), see the theory notes indexed in
`docs/README.md`, starting from `docs/theory/beam_beam_longitudinal_kick.md`.

### Replace a beam between turns

To replace a beam between turns, call `execute!` again on the same task.
Leave `start_turn` unset to continue from the next absolute turn. Use a
file-backed artifact with `append=true` to retain both windows.

```julia
using Octopus
emit = (1e-9, 1e-9, 1e-6)
a = Beam(64, CPUThreadsBackend; emit, reference=ReferenceParticle(:proton; E0=100e9))
b = Beam(64, CPUThreadsBackend; emit, reference=ReferenceParticle(:proton; E0=110e9))
lat = Lattice("R", DriftSpec(L=0.4); beam=a)
task = TrackingTask(lat; artifact=RunArtifact("windows.h5"; append=true))
execute!(task; turns=2)                # turns 0 and 1 on a
lat.beam = b
execute!(task; turns=2)                # turns 2 and 3 on b
read(TaskOutput("windows.h5"), :beam_references).current_value
```

An explicit `execute!(task, b; turns=2)` also selects the new beam for
that call. For two beams, use `execute!(pair, b, partner)` or update the
corresponding lattice attachment. The new beam supplies its reference,
population and particle storage. Each programmed reference must match its
slot at the entrance turn. The partner keeps its own ramp corrections.
Aperture loss bookkeeping follows the beam. Clear an existing tune or
reset binding with `clear_particle_tunes!(task)` or
`clear_phase_space_reset!(task)` before replacing its particles.

`BeamSwapAction` was removed. A window starts before the first element.
Moving a mid-turn replacement there can change which kicks survive.
Use a custom `AbstractBeamAction` for a callback at a specific placement.
Multi-rank execution refuses such actions.

## Measure Execution Policies

Which policy runs a task fastest is a measurement, not an option of the run
(plan step 8, owner decision 3 of 2026-12-05). `measure_execution` runs a
`TrackingTask` or a `StrongStrongTask` under each policy of `variants` on
copies (of the task, its hooks and its beams, with a throwaway in-memory
artifact), and `best` ranks the report for a planned run length:

```julia
?measure_execution
?best
?ExecutionMeasurement
?ExecutionVariantMeasurement
?ExecutionRanking

report = measure_execution(task, beam;
    variants = ["t128" => CUDAExecutionPolicy(launch = CUDALaunchConfig(threads = 128)),
                "t256" => CUDAExecutionPolicy(launch = CUDALaunchConfig(threads = 256))],
    turns = 20, repeats = 5)
best(report; planned_turns = 100_000).policy
```

Each call starts from the caller's turn on fresh copies. The task and beam
selection follow `execute!`. Copies use the policy's storage, with
`storage_moved` recording a change. The caller keeps the original task,
beam, artifact, knobs and RNG state. Multi-process policies require separate
launches. External side effects of user callbacks remain the caller's
responsibility.

Read `v.fit` for setup, per-turn slope, slope range and the second set of
samples. The measurement compares the requested length with half as many
turns rounded down. A one-turn measurement also runs two turns, which a
finite program must support. The original `v.turn_seconds` distribution
includes amortized setup. `best` charges compile cost and setup once, then
projects the slope. It flags uncertain slopes and falls back to the
amortized rate for a negative setup or nonpositive slope. Compare cold
compile costs in separate processes because the first call can compile
code shared by other variants.

The first policy is the reference. A call failure warns once and leaves
an excluded row with `v.error`. A failed reference leaves the other
results unjudged. `best` requires at least one eligible match. Explicit
`match_rule` functions take precedence. CPU versus CUDA and CUDA segment
changes use the [generic rounding rule](design/rounding_policy.md) at the
end of the same window. Other comparisons require bitwise agreement for
repeatable runs or use the measured repeat spreads. See `?measure_execution`
for the detailed rules and `?ExecutionVariantMeasurement` for the fields.

## Knob Control

Deferred parameter expressions over named knobs; design note in
`docs/knob_control.md`. Use Julia help:

```julia
?@knob
?@knob_expr
?knobs
?KnobNamespace
?set_knob!
?knob_value
?resolve_knobs
?knob_report
?knob_dependencies
?knob_dependents
?knob_derivative
?knob_symbolic
?knob_from_symbolic
?knob_symbolics_available
?KnobEffectivenessContract
```

## Turn values and reference programs

Use an absolute turn number starting at zero. A table covers exactly its rows.
A program holds its first and last values outside its interval. A named pure
function needs a nominal value and must be tabulated before saving a machine.
An expression built with a live knob reference sees changes at the next
execution. Reading a static knob through its namespace captures a number.

```julia
energies = [2.5e9, 2.5001e9, 2.5002e9]
energy = @knob ring.E0 = TurnProgram(energies)
voltage = @knob ring.voltage = 2.0e5
ref = ReferenceParticle(:proton; E0=energy)
phase = TurnValue([0.2, 0.3]; name="phase")
cavity = ThinRFCavitySpec(; harmon=1, voltage=voltage * (1 + 1e-5 * TURN),
                          phase=phase, reference=ref)
task = TrackingTask((DriftSpec(L=100.0), cavity); reference_program=ref)
beam = Beam(128, CPUThreadsExecutionPolicy(), Float64; reference=ref,
            npart=1e10, emit=(1e-8, 1e-8, 1e-4))
audit = with_execution_audit(() -> execute!(task, beam; turns=2))
only(r.values for r in execution_receipts(audit) if r.consumer === :turn_values)
```

`reference_program` replaces the `ReferenceRamp` action. Use program knobs
for companion fields, including the output of `synchronous_phase_program`.
A beam constructed on a program starts at the nominal energy. Its
reference advances at successful window completion. The program specifies
the **entrance** energy of each turn. Without an accelerating station,
momentum normalisation changes after the last element before task observers.
The `:turn_values` receipt reports `reference_program.profile == :boundary`.

With a `ThinAcceleratingCavitySpec`, the profile is `:per_cavity`. Here
the same 50 kV station is visited twice. The corrector acts at the
intermediate momentum.

```julia
e = @knob cycle.energy = TurnProgram([2.5e9, 2.5001e9, 2.5002e9])
ref = ReferenceParticle(:proton; E0=e)
station = ThinAcceleratingCavitySpec(1.3e9; voltage=5e4)
cells = (station, CorrectorSpec(hkick=1e-5), DriftSpec(L=2.), station)
task = TrackingTask(cells; reference_program=ref)
beam = Beam(128, CPUThreadsExecutionPolicy(), Float64; reference=ref,
            npart=1e10, emit=(1e-8, 1e-8, 1e-4))
execute!(task, beam; turns=2)
@assert beam.reference.E0 == 2.5002e9
```

Use the physical voltage alone to take the local reference automatically,
including on downstream finite RF and crab cavities. A declared energy
must read the program knob and match the local energy. The design gain is
`charge * voltage * cos(phase)` in eV. Phase zero is on crest. The helper
`synchronous_phase_program` uses the sine convention of a thin ring RF
cavity, on the side that is stable for `charge * voltage > 0` above transition.
Below transition, or for a negative product above it, use `π .- phases`.
For an accelerating cavity subtract π/2 from the resulting phases. Taking
them from π/2 instead gives the same design gain and an unstable bucket.
A program holds its first phase before it starts, so a ramp that starts
late needs its first energy repeated once (`?synchronous_phase_program`).
Each accelerating kick rescales the momenta in place. The gains must
reach the next programmed entrance, including the last turn of a window
and any held flat top. The host rejects a mismatch before tracking that
turn. Harmonic RF uses the design revolution period with each interval
at its local speed. See the [derivation](theory/programmed_ring.md).

Keep geometry fixed within a window. Use a new window for a change of
length. The external step requires a finite, positive momentum ratio
in the coordinate precision. The host checks it before tracking that turn.
For Float32 coordinates, a relative momentum step up to
`10eps(Float32)` (about 1.2e-6) uses [compensated scaling](theory/programmed_ring.md#small-float32-steps)
at the boundary or at the accelerating station. Continue with the same
task, program and coordinate arrays in particle order to keep the residuals
between windows. A fresh start, a new beam or a larger step clears them.
The first small step needs 12 bytes per local particle. A continued window
can hold two copies until it commits. This corrects rescaling only. The
rest of a Float32 line still rounds each element's coordinates.
For two live beams, pass `reference_programs=(ref1, ref2)` to
`StrongStrongTask`. Use `nothing` in either slot for a beam without a
program. The default is `(nothing, nothing)`. Each programmed beam needs a
numeric entrance reference matching its turn, species and energy. A saved
design reference must match the program of that lattice. Each line can use
either profile. Here the proton beam changes units after the collision.
The electron beam crosses a 50 MV station before the collision and loses
50 MeV there on each turn.

```julia
using Octopus
a = @knob collider.proton = TurnProgram([2.5e9, 2.6e9, 2.7e9])
b = @knob collider.electron = TurnProgram([3.5e9, 3.45e9, 3.4e9])
refs = (ReferenceParticle(:proton; E0=a), ReferenceParticle(:electron; E0=b))
policy = CPUThreadsExecutionPolicy(threads=4)
beams = ntuple(i -> Beam(128, policy, Float64; reference=refs[i],
    npart=i*1e9, emit=(1e-8, 2e-8, 1e-6), rng_id=900+i), 2)
station = ThinAcceleratingCavitySpec(4e8; voltage=5e7)
ip = StrongStrongCollision(:ip)
task = StrongStrongTask((ip,), (station, ip); policy, reference_programs=refs)
audit = with_execution_audit(() -> execute!(task, beams...; turns=2))
hits = [r.values for r in execution_receipts(audit) if r.consumer === :strong_strong_collision]
@assert [(h.E0_1, h.E0_2) for h in hits] == [(2.5e9, 3.45e9), (2.6e9, 3.4e9)]
@assert beams[1].reference.E0 == 2.7e9 && beams[2].reference.E0 == 3.4e9
```

Read the `:strong_strong_collision` receipts for the physical scales
`kbb1` and `kbb2`. With a program, each hit also carries the marker
`label` and the local energies `E0_1` and `E0_2` in eV. An explicit
scale stays fixed, including zero. The solver configuration retains
the user's overrides. The configuration report leaves an energy-dependent
scale unresolved until the turn runs. A derived scale uses the other
bunch's population. A lost particle still takes its share of charge
with it. Both beams can reuse a solver and share a turn source.

With `record_turn_values=true`, read the entrance inputs at
`beam1/reference_program@0.E0` and `beam2/reference_program@0.E0`
for the energy keys in this example. Other keys retain their own names.
The [reference rows](design/run_artifact.md) keep both window endpoints.
The two beams and their generators advance together after successful
output. For MPI use identical definitions on each rank. See the
[paired admission checks](design/multi_process_policy.md#paired-reference-programs).

For a divided `TrackingTask`, load Octopus and MPI as packages. Under
a two-rank launcher, use the same policy for the beam and the task.
For example, with the cells and reference above, each process runs

```julia
using MPI
policy = MultiProcessExecutionPolicy(ranks=2, turn_value_buffer=7)
beam = Beam(129, policy, Float64; reference=ref, npart=1e10,
            emit=(1e-8, 1e-8, 1e-4), rng_id=13)
task = TrackingTask(cells; policy, reference_program=ref, record_turn_times=true)
execute!(task, beam; turns=2)
@assert beam.reference.E0 == 2.5002e9
info = run_communicator(task)
local_seconds = turn_timings(task)
slowest_seconds = max_turn_timings(task)  # all ranks participate
```

For both task types, `run_communicator(task)` reads the completed
multi-process window's `rank`, `nranks`, `resolved_by` and `threads`
locally without an audit. It returns `nothing` for ordinary CPU and
CUDA runs. `turn_timings(task)` returns a local copy in seconds. To
get each turn's maximum, every rank calls `max_turn_timings(task)`
in the same order on the same completed window, on the main thread
before `MPI.Finalize()`. Timing is opt-in. With timing disabled on
all ranks the result is empty.

The 129 slots are global. Use identical line and observer definitions,
species, precision, turn window, program, seed and output settings on
every rank. Keep knobs and specs fixed during the call. Task and line
actions and observers with a `PredicateSchedule` remain unavailable at
more than one rank. Only rank zero writes the artifact.

The host shares sources by identity and evaluates each row in Float64
before conversion to the tracking precision. A matrix table has one output
per column, selected with `source[i]`. `turn_value(phase, 1)` returns `0.3`.
A line of tables, functions and programs can start at any turn with
`execute!(...; start_turn)`.

The line first compiles with every source at its nominal, and so does an
analysis such as `one_turn_matrix` or a bare compiled map. The nominal must
be a valid setting. A table reads zero there unless you give `nominal`,
which switches a driven quadrupole off and is refused for a beam size or an
aperture. An expression such as `1e-6/TURN` is refused for the same reason.

Conditions are not part of the expression language. Julia evaluates
`TURN == 1` at once and answers `false`. Use a named function,
`TurnValue(n -> n == 1 ? 1e-3 : 0.0; name="pulse", nominal=0.0)`.

Use a turn value for a physical scalar or an entry of a fixed-size
collection. For example, this line steers the beam as a quadrupole passes
through zero strength. Both placements read the same source once per turn.

```julia
drive = TurnValue([0.02, 0.0, -0.02]; nominal=0.01, name="drive")
lens = QuadrupoleSpec(; L=0.4, k1=drive)
steer = CorrectorSpec(; L=0.1, hkick=1e-4 * drive)
line = BeamLine("cell", lens, steer)
task = TrackingTask(line; policy=CPUThreadsExecutionPolicy(threads=1))
execute!(task, beam; turns=3)
```

The same rule applies to thin and thick multipole coefficients, solenoids,
apertures, optics and dispersion maps, boosts, radiation, cavities and the
physical inputs of a Gaussian strong beam. Its `coupling` stays fixed, so
vary the `covariance` instead. Use the stored strength tuple
(e.g. `kn=(0.,drive)`) for a placement override. On a thick magnet
`set_param!` also requires the stored tuple. For example, after
`q = QuadrupoleSpec(L=0.4)`, use `set_param!(q, :kn, (0.,drive))` for
the normal gradient or `set_param!(q, :ks, (0.,drive))` for the skew
gradient. Each write replaces the whole tuple. The constructor names
`k1` and `k1s` are refused on an existing quadrupole. On a solenoid,
use `kskew` for skew multipoles because `ks` sets the solenoid field.

An aperture's `dx` and `dy` can vary.
A patch can vary its time offset only. The frame follows the patch's spatial
offsets and angles. A bend can vary its field `b0` at fixed curvature `h`.
The angle spelling changes the curvature too, so it stays fixed.

An element or an entire `BeamLine` can move each turn. Offsets in metres
(`x_offset`, `y_offset`, `z_offset`) and angles in radians (`x_pitch`,
`y_pitch`, `tilt`, `ref_tilt`) use the same sources as fields in the body.
For example, the first lens below follows the table and the second
placement moves in the opposite direction. The girder rotates as a unit.

```julia
dx = TurnValue([0., 2e-5, -2e-5]; name="vibration")
q = QuadrupoleSpec(; name="Q", L=0.4, k1=0.1, x_offset=dx)
girder = BeamLine("G", q, q; tilt=0.01*TURN)
girder[2].x_offset = -dx
out = RunArtifact(; storage=:memory, record_turn_values=true)
execute!(TrackingTask(girder; artifact=out), beam; turns=3)
motion = only(turn_value_provenance(out))
motion.field_labels
```

`tilt` rolls the body relative to its design. `ref_tilt` rolls the
design itself, including the faces of a displaced parent assembly.
`survey` has no turn argument. Use numeric rolls for a floor plan.
A bare compiled map tracks its nominal settings. A task needs the
spec to update them. A line with its own placement stays whole even
at zero displacement. Set it up before building the task. A later
change that turns a structural line into a physical assembly requires
a new task. An assembly's recorded index is its first member's position.
An empty physical assembly takes one position of its own.

Place a moving Gaussian through `GaussianStrongBeamSpec`. The live beam
keeps its identity inside the changing frame. To record luminosity for
a wrapped beam use `luminosity_tracking=:fused` on CPU. The isolated
route cannot record it, including on CUDA. Without an artifact both
backends can track it.

Counts, integration choices, methods, flags, names, array shapes,
`misalign_convention`, lengths, curvature and spatial patch inputs
stay fixed. A marker ignores body alignment errors exactly. A phase-space
reset and the persistent `particle_tunes` variant of Linear6D require
the default frame. The latter requires static optics. Without a reference program a thin accelerating
cavity can read a turn value on its single pass at turn zero. Its realised gain determines the energy for
following physical-input thin cavities and the beam's exit reference.
A zero-turn call leaves that reference unchanged.

Under `with_execution_audit`, the `:turn_values` receipt reports the
window, beam, source metadata, field labels, fills, realisers, reference
program, recompiles and host time. Each dynamic beam has a receipt.
`element_help(:quadrupole)` lists the fields of a kind that accept a turn
value. See the [design](design/turn_values.md) for the decisions.

### Generators and buffering

Use a generator when an input depends on its previous state. This example
shares the same kick between a corrector and a second corrector that acts
two turns later. The delayed kick is zero for the first two turns.

```julia
walk = RandomWalk(1e-6; rng_id=41)
drive = OrnsteinUhlenbeck(2e-6, 40.0; rng_id=42)
line = (CorrectorSpec(hkick=walk + drive), CorrectorSpec(hkick=delay(walk, 2)))
policy = CPUThreadsExecutionPolicy(turn_value_buffer=7)
art = RunArtifact(; storage=:memory, append=true, record_turn_values=true)
t = TrackingTask(line; policy, artifact=art)
b = Beam(64, policy, Float64; rng_id=43)
execute!(t, b; turns=9)
execute!(t, b; turns=3)
windows = turn_value_provenance(art)
@assert windows[2].first_turn == 9
@assert windows[2].fields[1,2] == windows[1].values[8,1]
```

`RandomWalk` takes the rms of an increment. `OrnsteinUhlenbeck` takes the
stationary rms and correlation time in turns. From a fixed start its rms
grows as `sigma*sqrt(1-exp(-2(n+1)/tau))`. Both start from `initial`
(default zero) and take the first step at turn zero. A positive explicit
`rng_id` is required. The counter uses the execution's seed, method,
absolute turn and lane. A delayed generator advances once per turn even
when its only use is delayed.

For a deterministic Julia iterator use
`TurnValue((sin(n/10) for n in 0:99); name="phase", nominal=0)`.
Return a scalar or a fixed tuple matching the nominal. Keep all changing
data in the state returned by `iterate`. The state must have a stable type
and support `deepcopy`. The iterator itself must stay unchanged. The host
can call it ahead of tracking, so it must have no external side effects.
Exhaustion is an error at the first missing turn.

Reuse one declaration across placements, delays and the two beams of a
single task. A generator requires consecutive execution windows starting
at zero. A second task needs a new declaration. A `deepcopy` of a task
retains the same generator declarations. Once one task has claimed a
generator, the other cannot advance it, even with a cached line. To
compare execution policies from the current position, use
`measure_execution`, which advances private copies of the state.
Use the recorded series to inspect generators. Direct `turn_value`
queries, machine snapshots containing generators and restart from
the reserved `state` group are unsupported.

All three execution policies accept `turn_value_buffer`. The default 0
evaluates each row at its turn. A positive integer prepares at most that
many rows per fill, stopping at the end of the requested window.
`:auto` takes as many complete rows as fit in the remaining 64 MiB
process budget, up to the window length. A row includes both beam plans.
If other windows leave less than one row free, the new window evaluates
each turn in its working registers with zero lookahead. The request in
the receipt stays `:auto`. A lone window can buffer one oversized row.
MPI ranks use the smallest automatic capacity available across ranks.
The size stays fixed for that window. Explicit sizes bypass the budget.
An empty window consumes no rows. A task with no dynamic fields reports
a nondefault request as inactive. The `:turn_values` receipt gives the
request, resolved `turn_value_buffer`, row capacity (`rows`), `row_bytes`,
storage in `bytes`, `budget` and actual `fills`. At zero lookahead the
receipt counts the current register row. With lookahead it counts the
allocated chunk, excluding the working registers and delay history.
Artifact `capacity` still controls when completed rows are written.

On multiple MPI ranks each ordinary fill compares a digest. When a
chunk differs, the ranks compare individual rows and stop at the first
disagreement. Every turn still checks for a local validation failure.
For a reference program, the same vote checks the next entrance,
including the last one, and the local accelerating maps. A difference
in entrance 9 can therefore stop turn 8 even when the input rows
through turn 8 agree. The host validates each turn before tracking.
If a window fails, the task cursor and generator state stay at the
window entrance. The artifact can contain a completed prefix. The beam
can already have moved, so retry with the entrance coordinates.

## Turn Modulation

Use a source as part of a physical field expression. A phase error is
additive, in radians. An amplitude error is a dimensionless fraction.
Use one source object for both strengths when one driver excites both
planes. This two-harmonic example shares a driver on the first harmonic.

```julia
set_global_rng!(seed=42, method=:philox)
phase_error = WhiteNoise(1e-3; rng_id=11, lane=1, name="phase error")
d = PinkNoise(1e-4; rng_id=12, lane=3, octaves=12, name="driver")
crab = ThinCrabCavitySpec(; name="CC", frequency=197e6,
    phase=(0.1 + phase_error, 0.0),
    strengthX=(2e-3 * (1 + d), -5e-4),
    strengthY=(1e-4 * (1 + d), 0.0))
art = RunArtifact(; storage=:memory, append=true, record_turn_values=true)
task = TrackingTask((crab,); artifact=art)
beam = Beam(128, CPUThreadsExecutionPolicy(), Float64; rng_id=1)
execute!(task, beam; turns=3)
execute!(task, beam; turns=2)
first_window, second_window = turn_value_provenance(art)
@assert first_window.values == read(TaskOutput(art), :turn_values)[1].values
@assert second_window.first_turn == 3
i = only(findall(p -> p.field == "strengthX[1]", first_window.placements))
@assert first_window.fields[1,i] === 2e-3 * (1 + turn_value(d,0))
```

Every stochastic source takes an explicit positive `rng_id`. The live
`lane` defaults to 1. Inspect `turn_source_option_schema(PinkNoise)`
for the range and defaults. Separate declarations are independent objects
even when their parameters are identical. Coincident counter cells cause
a warning. Pink octave `k` (starting at zero) uses component
`1024 + lane + 64*(k+1)` and turn `n >> k`. For example, white lane 65
and pink lane 1 share the first octave on the same stream. Reuse an object
or a program knob to request sharing explicitly.

```julia
xy = CorrelatedNoise([1.0 0.6; 0.6 2.0]; rng_id=13, lanes=(1,2))
kicker = KickerSpec(; hkick=1e-5*xy[1], vkick=1e-5*xy[2])
later = delay(xy[2], 3)
@assert turn_value(later, 2) == 0.0
@assert turn_value(later, 7) === turn_value(xy, 4)[2]
```

`CorrelatedNoise` uses the lower Cholesky factor of a symmetric positive
definite covariance. A delayed output takes its nominal value before the
lag elapses. Use `turn_value(v,n; seed=42,method=:philox)` to inspect a
source without changing global RNG settings. Each call prepares its
sources afresh, so read a spectral series from `spectral_turn_table`.

Use `SpectralNoise(1e-5, (1/128, 0.25), :pink; rng_id=14, turns=1024)`
for a band in cycles per turn. With `f_rev` supplied, give the edges in
Hz. The shape is a power density. A zero lower edge includes DC for
finite density and skips it for positive infinity, including `:pink`.
The recorded `dc` is `:included`, `:skipped` or `:excluded`. The rms
includes the constant offset. Fixed magnitudes give the prescribed
scalar rms over the full period. With `amplitudes=:rayleigh` the
expected mean square equals the squared target rms.

Use a matrix to vary the correlation with frequency. In this example
the two kickers have common motion up to 0.1 cycles per turn and
independent motion above that frequency.

```julia
S(f) = f <= 0.1 ? [1. 1.; 1. 1.] : [1. 0.; 0. 1.]
v = SpectralNoise((1e-6, 2e-6), (0., 0.5), "steering" => S;
                  rng_id=15, lanes=(3, 7), turns=1024, amplitudes=:rayleigh)
line = (HKickerSpec(hkick=v[1]), VKickerSpec(vkick=v[2]))
```

Give one rms and a distinct lane per channel. Each matrix must be
Hermitian positive semidefinite and real at DC and Nyquist. Return
`Inf` at zero to omit the entire DC bin. The joint output powers and
complex coherence are ensemble targets, including with fixed input
magnitudes. See the [normalization and key convention](design/spectral_turn_table.md#current-convention).

A task shares the synthesized table across both beams, static knob
retunes and loss-record changes. A later window warns if the current
seed differs from a retained table's seed. The next compile uses the
new seed. Each custom shape must be pure. Construct a new source to
change the shape. Execution measurements use private caches.

An offline table is known by its data alone. Two tables with one seed, id
and lane share every phase and are fully correlated. The overlap check
warns if their data are equal, and is silent if only the rms, the band or
the shape differs. Give independent tables distinct ids or lanes.

Machine snapshots accept offline tables. For example,
`spectral_turn_table(:pink, 1e-5, (0., 0.25); seed=42, rng_id=14, lane=1, turns=1024)`
keeps its DC status even with a custom name. The offline lane defaults
to zero. Supply the live lane or lanes to match that source.

**Migration from the earlier cavity rules**

| Earlier input | Current input |
|---|---|
| `phase_noise` | Pass `phase=phi+r` on RF, or `phi_i+r_i` in the crab phase tuple. Use lane 1 on RF and lane `i` on crab harmonic `i`. |
| `strength_noise` | Use `strength=S*(1+d)` or `voltage=V*(1+d)` on RF, with lane 2. On a crab use lane `N+i` and the same `d_i` for both planes. |
| `TurnTable(offsets; name)` | Use `TurnValue(offsets; name)` and include the offset in the field expression. |
| `spectral_turn_table(...; slot)` | Use `lane`. |
| `record_turn_modulation` | Use `record_turn_values` on the artifact. |
| `turn_modulation_provenance` or `:turn_modulation` | Use `turn_value_provenance` or `read(out, :turn_values)` for new files. |

Both tracking precisions use Float64 draws and expressions. Float32 inputs
can therefore round differently. Modulating the RF voltage before computing
strength can change Float64 rounding too. The normalized strength route
preserves the old multiplication order.

**Reading a window**

Version 1 of `/turn_values/<slot>` always carries provenance for a dynamic
window. A static window contributes no group. Each `placements` entry
identifies a field, beam, line index and name, with `source_ids` pointing
into `sources`. The index counts every placement in tracking order,
observers and collision markers included. Unnamed bare placements use `#<index>`. The reference
program uses index zero. On a two-beam run a shared source appears once
in the combined record. Its first beam owns the data and both fields
reference its id.

With `record_turn_values=true`, rows in `values` and `fields` are turns
starting at `first_turn`. Use `value_labels` and `field_labels` for column
order. The former matrix contains each source's outputs, the latter the
physical inputs used for construction before conversion to the tracking
precision. With the default `false` both matrices are `nothing`. A requested
record with no completed turns has zero rows. `turns` is the requested
count and `rows` counts stored rows. A short series warns. A torn group
or unsupported version names its path and refuses continuation.

For a file with legacy `/turn_modulation` offsets, read compatible products
directly, for example `read(out, :moments; name="m")`. Use the old reader
at [38bba821](https://github.com/xud929/Octopus.jl/tree/38bba821) in a
separate checkout to recover offsets. Start a new artifact for new runs.
See [the crab example](../examples/crab_cavity_noise.jl) for a full run.

## Beam And Runtime Helpers

Use Julia help:

```julia
?Beam
?Phase6DRep
?beam_statistics
?write_beam_coordinates
?read_beam_coordinates
?track_particle
?compile_runtime
?runtime_type
?runtime_variants
?runtime_examples
?tracking_method
?TrackingContext
?with_turn
?with_index_offset
?survey
?FloorFrame
```

`survey(elements)` returns the floor plan: one `FloorFrame` (global `X, Y, Z`,
`theta, phi, psi` and the exit arc position `s`) per element exit in MAD-X
`SURVEY` conventions, for a line spec, a `BeamLine` or a tuple of placements
(`docs/theory/floor_plan_survey.md`; checked element for element against a
committed MAD-X `SURVEY` reference by `MADXSurveyConsistencyContract`).
Supply element specs for geometry. A compiled operation may retain its
length while losing design orientation, so `survey` refuses it by type.

When ForwardDiff promotes a fixed length along with a field such as
`ThinRFCavitySpec` strength, the survey reads the length's value in
`Float64`. The map keeps its dual parameters. A nonzero partial in
`L` itself, including a nested partial, is refused by the survey.
Use fixed geometry when differentiating a field through a task.

A line may hold several cavities with ForwardDiff duals in their
fields. The reference chain compares neighbouring energies and then
their derivatives at the same tolerance. After a
`ThinAcceleratingCavitySpec` the next energy must follow the exit. Give
the next cavity `gamma0 = compile_runtime(spec).gamma1`, where `spec` is
the accelerating cavity without offsets, pitches or rolls. Beside a
voltage give `e0 = gamma0*mc2`, and the particle's `charge` unless it
is 1. After a ring cavity repeat what it declares, its `gamma0`, or its
`e0` and `mc2`. Beside a strength that is `gamma0 = e0/mc2`. A plain
number is refused when the exit has a derivative, since the next map
would lose it.

A plain number is also refused where the derivative cancels and only
roundoff is left, as behind a zero crossing, a closed bump, whole periods
in a phase or an energy-recovery pair. The check cannot tell that
roundoff from a small real derivative. A sum of your own, such as
`e0 + voltage*cos(phase)`, can differ by roundoff there, and in second
derivatives, and is then refused as well. Follow the exit of each cavity
in turn and the line passes. On crest with a phase of exactly zero the
first derivative is exactly zero, and a plain number passes.

A plain `strength` beside `gamma0` holds the normalised kick fixed. Use
the voltage form to hold the voltage fixed. If `spec` holds a turn value,
read `compile_runtime(spec).base.gamma1` and choose a nominal that
gives the turn's own exit. `ReferenceParticle` and
`reference_program` hold plain energies and take no derivative. An
accelerating line without a program runs for one turn, so write
several turns as one line.

Dual coordinates also track through a `Beam`. See
[what a beam keeps and refuses](#derivatives-through-a-beam).

Composition omits `nothing` children. A runtime tuple passed to `track!`,
`one_turn_matrix` or `analyze` must instead contain callable operations.
Only fused tracking traverses nested tuples. Use a compiled line for a
nested operation in analysis. The host checks the call shape before the
first operation runs. A callable can still fail on its actual arguments.

Bare CUDA `track!` checks the compiled elements against the coordinate
type before planning the first kernel. For a modulated cavity it checks
the nominal map. Use a matching beam when an input such as the RF
frequency would overflow in the narrower type. Bare CPU calls retain
their existing conversion behavior.

Precision, one rule for every element kind (owner decision 2026-10-16):
`Beam(n, policy, Float32)` is a `Float32` beam, and it needs `Float32` elements
everywhere. Every kind's untyped constructor compiles in the type its
parameters promote to over a `Float64` floor (`numeric_type(spec)`), and every
kind has a typed form, `Spec{Float32}(; ...)` or `Spec(; numeric_type=Float32,
...)` by keyword (`QuadrupoleSpec{Float32}(L=0.5, k1=0.3)`,
`ThinRFCavitySpec{Float32}(frequency; ...)`, `ThinCrabCavitySpec{N,Float32}`,
`LumpedRadSpec{Float32}`; `element_help(kind)` lists `numeric_type` for each),
which stores `numeric_type = Float32` and compiles the `Float32` element (a
`numeric_type` keyword unequal to the type parameter is refused by name). A
beam whose element type differs from an element's is refused when the task
compiles the line, by name, on both backends and in either direction, with the
remedy naming the kind's typed form; the marker included (`MarkerSpec{Float32}`
types its placement frames; fix I, 2026-10-17) (`current_runtime.md`, "Current
Backends", with the 31-kind measurement). The same section states how the
CPU and CUDA results of a kind are judged (the rounding policy,
`design/rounding_policy.md`, as the rounding simplification batch landed it,
2026-12-12): no kind declares a per-kind class; the rounding reader judges the
suite's instance set (the CPU arm bitwise against itself; G, CPU against CUDA
within 32 x max(envT, 1) ulps of each coordinate's scale, envT from eight
perturbed CPU runs; X, each arm within C_A(P) x max(envX, 1) of its 256-bit
result; the coordinates the exact map leaves untouched bitwise), and a B not yet
rewritten keeps a declared class with its open `todo.md` row.

A Float64 literal may narrow in a Float32 element. To use BigFloat inputs,
leave the element untyped for promotion or specify `numeric_type=BigFloat`.
A narrower floating-point constructor rejects the conversion by parameter
name. A knob stays live until its value is resolved.
`ElementTrackingBackendConsistencyContract` judges G alone, on the caller's
line, beam, turns and seed across two backends (no 256-bit build of a caller's
line), and reports it in its metrics `:rounding_judged`, `:rounding_violations`,
`:rounding_diagnostic`, `:rounding_note`, `:rounding_summary` and
`:rounding_turns` (renamed in that batch with no alias; a line holding a member
whose declared class bounds CPU against CUDA is NOT JUDGED and named there);
`validation/tracking_backend_consistency.jl` runs it on every instance of the set
but the `:cpu` rows.

A strong-strong collision runs in one numeric type, the solver's, defined when
it is constructed (the owner's rules of 2026-12-07 and 2026-12-24).
`PICPoissonSolver{Float32}(; ...)` (and `GaussianPoissonSolver{T}`,
`SpectralPoissonSolver{T}`, `GaussianPICPoissonSolver{T}`) chooses it.

A `Float32` solver takes `Float64` beams. The line stays in `Float64` and the
collision runs on `Float32` copies of the beams, which receive the change of
every coordinate. In the [original comparison](history/float32_solver_on_float64_beams_2026_12_24.md),
before the Float64 PIC solver used slice ordering, switching to a Float32
solver cut a soft-Gaussian turn from 1287 to 178 ms and a PIC turn from
998 to 439 ms on an RTX 4500 Ada. The test used 10 million particles per
beam, 15 slices and a 128 x 128 PIC mesh. The kicks then differed from a
`Float64` solver's by about 3e-6 (px), 3e-5 (py) and 2e-4 (pz) of their rms with
PIC, far below the sampling noise. Compare the two on your own mesh, since the
error in py grew about four times from a 128 to a 256 mesh. With
`virtual_drift=:chromatic` or `:exact` the proton's change of pz is wrong by
about a fifth, so use a `Float64` solver where that energy kick matters. The copies
take about 40 bytes per particle on the device
([design](design/float32_solver_on_float64_beams.md)).

```julia
solver = PICPoissonSolver{Float32}(; slicing=LongitudinalSlicing(nslices=15), grid=(128, 128))
ip = StrongStrongCollision(:ip; poisson_solver=solver)
```

A `Float64` solver on `Float32` beams is refused by name before anything moves,
by `execute!`, `configuration_report(task, beam1, beam2)` and every `collide!`.
The untyped
`PICPoissonSolver(; ...)` takes the beams' type at compile, every value given
converted to it (a value the beams' type cannot hold is refused by name).
A typed solver checks `kbb1`, `kbb2` and `luminosity_scale` at construction.
It rejects a finite nonzero override that would become infinite or zero
in the selected precision.
The two beams are of one type: a `Float32` beam colliding a `Float64` one is
refused by name on the same routes, whatever the solver, naming both beams'
types and the remedy (both beams built in one type, `Beam(N, backend, T; ...)`;
the owner's answer 2 of 2026-12-08, plan step 8).
Kicks, moments and the luminosity are all in the solver's type, so a `Float32`
solver forms a `Float32` luminosity (recorded widened to `Float64` in the run
artifact, exactly); a luminosity beyond `floatmax(Float32)` is non-finite (`Inf` on the
CPU routes, `NaN` on the CUDA PIC routes, which scale each overlap cell before
summing), warned once per
task and collision by name, the row kept, and a `Float64` solver on `Float64`
beams is the remedy.
`solver_configuration(solver).numeric_type` is `(type = T, source = :chosen |
:derived)`; the solver's `configuration_report` entry `:numeric_type` and the
`:strong_strong_collision` receipt say which type ran and where it came from.
Its `slice_ordered` field reports whether CUDA grouped the working copies
by slice. At matching precision this applies to beams with at least one
million particles and 15 slices each, except for Float64 soft-Gaussian
collisions. The original beams retain their particle order. See the
[storage costs](design/float32_solver_on_float64_beams.md).
An internal field workspace is the solver's own numerics, not judged by the
rule (the owner's answer 3 of 2026-12-08) and recorded beside it: the report
entry `:field_workspace_type` and the receipt's `field_workspace_type` name
the type the field mesh was solved in (`Float64` for `SpectralPoissonSolver` on
the CPU whatever the beams; on CUDA the beams' type, `Float32` under
`field_precision = :single`; the beams' type for the PIC and Gaussian-PIC
meshes; `nothing` for `GaussianPoissonSolver`, which has no mesh), and
`solver_help(SolverType)` prints the rule as "Field workspace: ...". Two lines
whose collision solvers are of one family and type but differ through an
option carried in the type (`GaussianPoissonSolver`'s `include_sigma_xy`,
`longitudinal_kick`) are refused naming the differing options and both values.
A snapshot writes an untyped solver with `numeric_type = "derived"` and reads
it back untyped.

### Derivatives through a Beam

A `Beam` keeps the derivatives of its coordinates. Its `charge`, `mc2`,
`E0` and `npart` are plain `Float64` numbers, and so is its reference.
A beam built with `reference`, or with `charge`, `mc2` and `E0`, therefore
refuses a derivative they would lose, before any particle moves. This
holds for the declared energy or particle of any cavity. It also holds
for the strength, voltage and phase of a `ThinAcceleratingCavitySpec`,
because they set the exit energy.

To keep such a derivative, leave the reference out of the beam and write
the energy into the line.

- Track the `Phase6DRep`, or a beam built with no keyword but `npart`.
  A `StrongStrongTask` takes beams only, and its luminosity needs `npart`.
- Every cavity declares its own reference. Beside a voltage give `mc2`
  and the beam's `charge`, which is 1 when left out. Behind an
  accelerating cavity the energy is its exit `gamma1`, read as described
  under [helpers](#beam-and-runtime-helpers) when the cavity has an offset
  or a turn value.
- Every strong beam takes `kbb = charge_weak*charge*npart*r0_weak/gamma`
  and `klum = npart*npart_weak/n_macro`. Here `gamma` is the one at its
  place, the entrance `gamma0` before the accelerating cavity and `gamma1`
  behind it.
- Every collision takes `kbb1 = charge1*charge2*r01*npart2/gamma` with
  beam 1's own `gamma` at the collision, and `kbb2` likewise. Collisions
  at different energies need a solver each. The solver must have the
  line's dual type, `GaussianPoissonSolver{T}`, and a slicing other than
  the default `:equal_area`.
- When the seed is the particle's `mc2` or `charge`, form these factors
  from it too. The classical radius is `r0 = RE*ME0/mc2`, and the `r0` of a
  `ReferenceParticle` is a plain number.

A plain kick scale is accepted, because it means a fixed kick. The values
are right and the derivative of the kick with the energy is lost. Nothing
warns of this. The same happens when a new beam with a plain reference is
built around coordinates that have passed such a cavity.

Observers and the loss and luminosity rows of a `RunArtifact` do not take
dual coordinates yet. They stop with an error after tracking has begun.

## Translate A MAD-X Lattice

`translate_madx` reads MAD-X source using a standalone Julia parser and
returns native `machine` and `lattice` records, the BEAM command's
`reference` (an explicit export result: the lattice carries none since API
migration stage 4C, and `machine` saves it as
`data[:design_references][:NAME]`), editable Julia code, and
source-located `diagnostics`. MAD-X and Python are optional validation tools;
the importer and emitted script need neither. The generated authoring format
is Julia; TOML remains the machine snapshot/exchange format.

```julia
translation = translate_madx("machine.seq"; output="machine.jl",
                             nst=8, integrator_order=4)
foreach(println, translation.diagnostics)
frames = survey(translation.lattice)
beam = Beam(N, policy; reference = translation.reference, ...)   # the BEAM reference, on the beam
machine = include("machine.jl")            # native constructors and knobs; also binds `reference`
```

`MATCH`, `TWISS`, `SURVEY` and supported related computation commands are
recognized and reported without executing or translating their workflows.
Skipping a match retains supplied settings. Missing dependencies and
unsupported construction effects are errors. The source definitions, beam
reference and versioned field/sign/phase conversions determine the native
numbers; filenames do not. See the public help for the accepted source
subset, options and source-interface normalization:

```julia
?translate_madx
?write_madx_julia
?MADXTranslation
?madx_translation_option_schema
?CorrectorSpec
?RFCavitySpec
?CrabCavitySpec
```

The three distributed element kinds have tracking derivations in
[`ptc_finite_length_elements.md`](theory/ptc_finite_length_elements.md).
Their PTC model and coordinate convention are explicit; the existing thin
cavity kinds retain their own models. Survey accepts a `Lattice` or a
one-lattice `Machine`, reads current geometry knobs, and rejects an
ambiguous machine rather than returning an empty table.

## Describe A Lattice

The machine description (design note `docs/design/machine_description.md`,
stage 2; record `docs/history/machine_description_stage2_2026_11_25.md`)
puts a top-level `BeamLine` into a `Lattice` record with the context the
line does not carry: the entrance `ReferenceParticle`, the knob root the
line's expressions must live under, and the numeric type every element
shares. The `@elements` block (`@element` for one declaration) declares
elements by registered kind name over the friendly constructors, the
binding name as each element's `name`, the header type as each element's
`numeric_type` (`Float64` when omitted), and `line(...)` as `BeamLine`; the
shipped DBA example declares its ring this way in a module, and
`examples/weak_strong_machine_description.jl` is the shipped shape of a
lattice whose definition of record is a file: `read_machine` retrieves its
lattice, saved IP optics and ordinary Beam initialization keywords. The
module derives the run's variant through `with_overrides` (noise sources on
the crab cavities), explicitly carries its saved data into the run machine,
and checks that the artifact embeds that machine. The MAD-X class
form (R11 of `docs/design/machine_description_followups.md`, 2026-11-26) is
one method on every kind's friendly constructor, `QuadrupoleSpec(Q; name =
"QF", k1 = 1.0)` -- in the block, `QF = quadrupole(RHIC.Q; k1 = 1.0)` -- a
new spec derived from a template of the SAME kind: a keyword replaces its
key, a named strength its slot in the stored tuple, a sector bend's `angle`
resets `h` and `b0`, the RBEND alias (`RBendSpec(template; ...)`) reads its
template as an RBEND and refolds the faces at the new angle; chains and knob
expressions are accepted; a wrong kind, a mixed `numeric_type` and a missing
`name` are refused by name; the template is never mutated and the snapshot
stores the resulting definition. The derived spec stores the label
`template`, the template's `name` (`QF` above stores `template = "Q"`; a chain
records the immediate template; no key when the template has none; a
`template` keyword on the class form is refused by name, the form records the
label itself; plan step 9 part (c), item (a) of the addendum after D18 in
`docs/design/machine_description.md`): a kind-independent stored key beside
`name` and `numeric_type`, read from one table (`_KIND_INDEPENDENT_SPEC_KEYS`)
by every consumer of those keys, provenance that no compile reads (a spec
with and without it compiles to the same runtime bit for bit), kept by the
keyword rebuild, the flexible form, the numeric retyping, a derived lattice
and the snapshot, which writes it as `template = "Q"` in the element's table
and reads it back as written (never looking the template up; the format stays
3). Element constructors and assignments accept a nonempty `AbstractString`
and store a `String`. A line cannot carry a `template` label. Placement
overrides cannot set it either. The MAD-X translator records the immediate
user-defined parent in the parser's canonical spelling. For example,
`QF: Q, K1 = 1.0` records `template = "q"`. Built-in families supply no label.
The native definition keeps its resolved parameters and deferred expressions.
The stored key of a removed spelling (one
table, `_REMOVED_STORED_KEYS`) -- a thin cavity's `beta0`, the radiation
element's `sigma`, the Gaussian strong beam's `mean` and `hvoffset` (removed in
the API cleanup), and the PTC finite-length cavities' `beta0` (removed in the
hygiene batch, 2026-12-06) -- is refused by name on every route (the owner's
ruling of 2026-12-05, carried out by plan step 4: the flexible form,
assignments and overrides, `set_param!`, the snapshot reader and writer, the
compile), with its replacement written out; the removed KEYWORD of each is
refused by its presence, so `LumpedRadSpec(; sigma = nothing)` and
`GaussianStrongBeamSpec(; mean = nothing, hvoffset = nothing)` are refused too
(plan step 5b, the owner's answer of 2026-12-06), and so are the Gaussian's
four slice-offset keywords given `nothing` (plan step 6, the owner's answer 8
of 2026-12-07): their keys stay parameters, the per-slice tuples
`offset_slices!` writes, absent for none (the constructor stores none of them;
until then it stored `nothing` under all four), and a stored `nothing` under
one, the removed keyword's stored form, is refused by name on every route (a
`nothing_only` row of the same table, the key's tuples accepted). A machine file written before the
spelling's removal stores some of them (every Gaussian strong beam `mean = {
nothing = true }`, `hvoffset = { nothing = true }` and, until plan step 6, the
four `slice_*offset = { nothing = true }`, every radiation element
of a snapshot written 2026-11-25 to 12-02 `sigma = (-1, -1, -1)`, and every
`rf_cavity` or `crab_cavity` the MAD-X translator wrote before 2026-12-06 its
`beta0`), and so does the snapshot a run artifact of that time embeds:
`read_machine` refuses it at the key's location; re-export the machine with
the current Octopus, or edit the file as the message writes (the `nothing`
lines and the sentinel are dropped, the sentinel with the `is_excitation =
true` an older writer stored beside it). Use Julia help:

```julia
?Lattice
?Machine
?ReferenceParticle
?@elements
?@element
?write_machine
?read_machine
?read_lattice
?machine_toml
?parse_machine
?with_overrides
?MachineOverlay
?read_overlay
?parse_overlay
?apply_overlay
?placement_table
?find_placements
?line_tree
?source_location
?machine_diff
?register_machine_data_type!
?machine_description_option_schema
```

```julia
ref = ReferenceParticle(; charge = 1, mc2 = PMASS_EV, E0 = 3.0e9)   # spelled once
@knob ring.qf_k1 = 1.5                       # `ring`: the knob root of the shipped modules

@elements begin                              # `@elements Float32 begin ... end` types the block
    QF   = quadrupole(L = 0.35, k1 = @knob_expr(ring.qf_k1))
    QD   = quadrupole(L = 0.25, k1 = -1.1)
    D    = drift(L = 0.6)
    B    = sbend(L = 1.0, angle = 0.2)
    RF   = thin_rf_cavity(500e6; voltage = 2e6, reference = ref)
    DBA_RING = line(QF, D, B, D, QD, D, B, D, QF, RF)
end

lattice = Lattice(DBA_RING; knob_root = :ring)   # adopts the line: name "DBA_RING"; no reference (the beam's)
beam    = Beam(N, policy; reference = ref, ...)       # the same object, spelled once
task   = TrackingTask(lattice)                        # the placements the bare line gives
result = analyze(TwissDispersionAnalysis(), lattice)  # one_turn_matrix(lattice) likewise
```

Two tripwires run when the lattice is built, so a convention becomes a
check. Every knob the line's expressions depend on, transitively and through
placement overrides, must sit under a declared root: a dependency outside
the roots, or any dependency when no root is declared, is refused by name
with the element's provenance path, the parameter, the knob path and the
remedy. Every element must carry the lattice's numeric type: a stored
`numeric_type` must equal `eltype`, and an untyped element passes when the
promotion of its stored numeric parameters over `eltype` is `eltype`, so a
kind with no numeric value passes and a wider literal is refused with the
typed-form remedy. The friendly constructors accept knob expressions since
this stage (design D10; `docs/knob_control.md`, section 2): a number is
converted, an expression is kept, and the folds build expression nodes, so
`k1 = @knob_expr(ring.qf_k1)` above stores the expression in `kn`; a
derivation the tree cannot express still refuses by name with the
flexible-form remedy (what still refuses: the RBend `chord` with an expression `angle`, the strong beams' optics and covariance keywords, the inert third components of the strong beam's `angle` and `curvature` (the stored `mean` that carried a third, whose constructor keyword the API cleanup removed, is refused on every route since plan step 4), the cavity's `harmon`, and every entry of a `LinearOptics` point, kept numeric on a measurement; the stage record lists each with its remedy). The
`ReferenceParticle` is the object the beam and the cavities take: `Beam(N,
policy; reference = ref)` in place of `charge`, `mc2`, `E0`, and
`thin_rf_cavity(f; voltage = V, reference = ref)` in place of `e0`, `mc2`,
`charge` (or `gamma0` beside `strength`), the one object spelled once
(see "Construct Beams" and "Construct Elements"; record
`docs/history/machine_description_reference_2026_11_25.md`; since 2026-11-26
the record stores the derived `p0c`, `gamma0`, `beta0`, `brho` and `r0`,
takes a species preset and any of four energy spellings with the typed key
kept, and the beam's `r0` comes from it, R3 and R4 of
`design/machine_description_followups.md`); no task yet
compares the beam's reference with a cavity's reference at compile, the
compile-path half of D12 (`todo.md`). A lattice carries no reference since
API migration stage 4C (2026-12-02; `docs/design/api_reference_and_task_interfaces.md`,
ruling 13): the beam carries the live one, a design reference is saved data of
the machine (`Machine(lattice; data = Dict(:design_references =>
Dict(:NAME => ref)))`), and `Lattice(...; reference = ...)` is refused by name
with both remedies. `Lattice` forwards `line_entries`, `s_positions`,
`find_entries` and `knob_report` to its line, and `eltype(lattice)` is its
numeric type. `StrongStrongTask` takes two lattices as it takes two lines,
one per beam, and a `Machine` since stage 3 (below).

**The top line owns the name** (API migration stage 2, 2026-12-02;
`docs/design/api_reference_and_task_interfaces.md`, stage 2 and the
coordinator rulings at its end). A `Lattice` stores no name: `lattice.name`
and `Octopus.name(lattice)` read `line_name(lattice.line)`, so renaming the
top line renames the lattice, and a `Machine` re-reads its keys at every
lookup, export and task admission. One builder serves every spelling:

| Spelling | Meaning |
|---|---|
| `Lattice(line; opts...)`, `Lattice(; line = line, opts...)` | adopt the line: `lattice.line === line`, its name, its paths |
| `Lattice("R", children...; opts...)` | compose a new top line `BeamLine("R", children...)` from elements, lines, hooks, tuples and vectors |
| `Lattice("R", (a, b))`, `Lattice("R", a)`, `Lattice("R", line1, line2)` | the same composition; a state-free child line dissolves (paths `R/LINE/...`) unless `expand = false` |
| `Lattice("R")`, `Lattice("R", ())`, `Lattice("R", nothing)`, `Lattice(; name = "R")` | the named empty lattice |
| `Lattice(children...; name = "R")`, `Lattice(; name = "R", line = input)`, `Lattice("R"; line = input)` | the keyword-name and forwarding counterparts of the composition |

`opts` are the lattice options `knob_root` and `eltype` (`reference` was one
until API migration stage 4C and is refused by name since); the
composing spellings also take `expand` and `tags`, handed to `BeamLine`.
See `machine_description_option_schema(:line)`. Pass a collection such as
`tags=(:arc, "cold")`. Each placement receives a set of symbols, including
the inherited tags of expanded children. Select them with
`find_entries(line, :cold)`. The empty default adds none. A scalar string,
a scalar symbol and non-label items are invalid. Ready-made entries already
own their tags and reject this keyword.
Refused by name with the remedy: no name and anything but one `BeamLine`;
two explicit names, even equal; positional children together with `line =`;
a `Lattice` or a `Machine` as an input or a child anywhere (`BeamLine` and
the task element tuples refuse it too; use `.line`); `expand` or `tags` on an
adopting spelling; an unknown option; a line parameter such as `x_offset` or
`numeric_type` (build the line with it, then adopt it), and `L` or `entries`,
which a composition computes from its children; an empty name; a `Symbol`
name or a second positional string; and an explicit name equal to the name of
a single input line, `Lattice("R"; line = L)` or `Lattice("R", L)` with
`line_name(L) == "R"`. That last spelling was the adoption idiom before stage
2 (it is how every example on this page read); composing would double every
path to `R/R/...`, so it is refused with the remedy `Lattice(L)`, and a
deliberate parent of the same name is spelled `Lattice(BeamLine("R", L))`.
The rule reads the effective input, the children `BeamLine` would place, so a
hole or a one-element tuple or vector around `L` (`Lattice("R", L, nothing)`,
`Lattice("R", (L,))`) is refused alike.
The old spelling with UNEQUAL names now composes: `Lattice("T"; line = DBA)`
keeps the name `T` and its paths gain the prefix (`T/DBA/QF`); adopt instead,
`Lattice(DBA)`, to keep the paths `DBA/QF`. A `nothing` anywhere among the
children of `BeamLine`, `Lattice`, `@elements` lines and the element tuples
and vectors of `TrackingTask` and `StrongStrongTask` is a hole, omitted
before any occurrence counter, selector, survey, aperture id, observer slot
or collision match: the result equals the one written without it, and an
all-`nothing` input is the empty line or task; a bare `TrackingTask(nothing)`
is refused (`()` is the empty task). A snapshot whose lattice table key
differs from its top line's name (writable before stage 2) is refused by the
reader, formats 1 and 2 alike, naming both remedies (a `name` on the top
line's table, or the table renamed); nothing is renamed on read.
`with_overrides(lattice, ...; name = "V")` renames the variant's private top
line only, so the variant keeps the source's paths and selectors.

`Machine` (stage 3; record
`docs/history/machine_description_stage3_2026_11_25.md`) is the facility's
namespace of lattices by name, in declaration order, with the knob roots the
lattices share: nothing about how lattices connect, no closure and no
interaction-point concept (design D5). A bare `Lattice` is a one-lattice
machine implicitly, so the single-ring user never sees this level;
`Machine(lattice)` spells it explicitly, and `analyze` and `one_turn_matrix`
take a one-lattice machine as they take the lattice. A task selects its
lattices by name with the machine as its provenance:
`StrongStrongTask(machine[:ESR], machine[:HSR]; machine = machine)` (beam 1
tracks the first; the same lattice twice is legal, two beams in one ring), and
`TrackingTask(machine[:HSR]; machine = machine)`; the Machine-taking task
forms are deprecated since API migration stage 5 and forward to these. In every form the task stores the placements the bare
line gives, so the runtime it compiles, its kernels and its per-turn work are
the tuple spelling's (the suite pins the compiled runtimes and the tracked
coordinates of the two spellings equal). One tripwire runs at construction,
the machine-level half of the knob-root check: a root two lattices declare
must be declared shared on the machine (`knob_root = :ip` below), and no two
distinct roots may overlap as dotted prefixes (`ring` and `ring.arc`); both
are refused by name with the remedy, as are a duplicate lattice name (also
when a top line renamed after construction makes one: the keys are re-read
at every lookup, export and task admission), an empty one, an
entry that is not a `Lattice`, an unknown name in `machine[:X]` (the message
lists the names held) and a machine of several lattices handed where one
line is wanted (`machine[:NAME]` is the remedy).
`keys`, `haskey`, `length` and iteration read it; `==` and `hash` are
structural; `show` is one line. Optional `data` holds user-selected saved
objects, with keys normalized to symbols. The outer mapping is copied and
values remain the user's objects. Saving data does not recalculate it, check
its physics validity or configure tracking. Use `read_machine(path).data`
to retrieve it; `read_lattice(path)` returns the lattice alone. A lattice
carries no reference since API migration stage 4C: each beam carries its live
one, and the machine saves the design references as data,
`data[:design_references][:NAME]` (a `Dict{Symbol,Any}` by lattice name, the
convention the snapshot migration and `translate_madx` use). A selected
lattice, `machine[:NAME]` or `read_lattice(path)`, comes without that data,
so a `TrackingTask` with a `reference_program` built on it skips the ramp's
design-reference check and warns once per process; keep the data with the
selection as the task's provenance, `TrackingTask(machine[:NAME]; machine =
machine)`, and the check compares the reference saved for the lattice the task
tracks. A program uses the current beam reference at the start of each window
and must match its species and energy. An accelerating station changes
the reference downstream in that turn. A declared cavity reference must
depend on the program knob and match the energy at that placement.

```julia
esr = Lattice(ESR; knob_root = (:esr, :ip))   # ESR = BeamLine("ESR", ...)
hsr = Lattice(HSR; knob_root = (:hsr, :ip))   # HSR = BeamLine("HSR", ...)
eic = Machine("EIC"; lattices = (esr, hsr), knob_root = :ip,   # `ip`: the root both rings read
              data = Dict(:design_references => Dict{Symbol,Any}(:ESR => electron, :HSR => proton)))
task = StrongStrongTask(eic[:ESR], eic[:HSR]; machine = eic, policy = policy, ...)  # beam 1 tracks ESR
keys(eic)                     # ("ESR", "HSR"), declaration order
eic[:HSR] === hsr             # true; eic["HSR"] likewise
Machine(esr) == Machine("ESR"; lattices = (esr,))   # the implicit one-lattice machine
```

**Snapshot A Machine** (stage 4; record
`docs/history/machine_description_stage4_2026_11_25.md`). The machine
description has a data form (design D13): `write_machine(path, machine)`
writes the TOML snapshot (`write_machine(path, lattice)` writes the implicit
one-lattice machine), with the tables a `TurnValue` holds in the sidecar
`<path without extension>.tables.h5` beside it, and `read_machine(path)`
reads it back into an equal machine, declaring the file's knobs in the
process (independent knobs first, then the dependent ones in dependency
order; a path already present with the same definition is kept, a
conflicting one refused by name; `receipt = true` returns what was declared,
kept, loaded and built). `machine_toml(machine)` is the text without a file
and `parse_machine(text; tables)` its reader, for a snapshot held in memory.
The file states what it is (`format`, each lattice's `eltype`, each element's
`kind` and `numeric_type`), holds the STORED parameters in the folded form
the friendly constructors produce, each value by its parameter's declared
`ParamMeta.type` (R8d, 2026-11-26: a tuple class as a plain array, a `Symbol`
class as a bare string, a value outside the class refused by name at write
and at read; `kn`, not `k1`; a hand-written `k1 = 1.0`
reads as the constructors fold it, since 2026-11-26, and is written back as
`kn`), knob expressions as
`{ expr = "..." }` in the knob grammar and never a resolved value beside one,
the knobs by dotted path, the hooks, markers and solvers by their option
schemas, and every placement with its provenance path; the emitter is
deterministic, so two snapshots of one machine are byte-identical and two
machines differ where their snapshots differ. Refused by name at write: a
value the format does not cover (a function-valued parameter: a
`TuneFunction`, a predicate schedule, an aperture callback, a spectral shape);
at read: an unknown format, key or kind, a bare string where a number
belongs, an undefined or conflicting knob, a member referencing nothing, a
sidecar digest that does not match (`?write_machine` is the format's one
source). The writer writes format 3 (API migration stage 4C, ruling 13): a
lattice table holds no `reference`, a design reference being a saved
`ReferenceParticle` in `[data] design_references`. Formats 1 and 2 stay
readable; a format-1 or -2 file whose lattice table carries a `reference` is
refused by name unless read with `migrate_references = true`
(`read_machine(path; ...)`, `parse_machine(text; ...)`, `read_machine(out; ...)`
for a run artifact), which moves each reference unchanged (its typed energy key
and value, a knob expression as a tree) into
`machine.data[:design_references][:NAME]` and names the lattices in the
receipt's `migrated_references`; writing the machine back writes format 3.
Format 2 added typed `[data]` and an Octopus
`include = ["magnets.toml", "cells.toml"]` directive, which format 3 keeps. Includes resolve relative
to the declaring file, can nest, and collect all definitions before resolving
references and knobs. Repeated canonical files load once; missing files,
cycles and conflicting definitions fail with their source paths. Include
order gives no overwrite priority. Placement order is `members`; lattice
order is `[machine].lattices`. `parse_machine(text)` requires self-contained
text; use `read_machine(path)` for includes. `read_machine(path; receipt=true)`
records files, digests and definition sources;
`source_location(receipt, "lattices.HSR.elements.QF")` locates a definition.
`write_machine(path, machine; split=:lattice)` or `split=:section` writes a
relative include bundle; the default `split=:none` writes a complete snapshot.
The older `read_machine(path1, path2, ...; name, knob_root)` still collects
complete machines' lattices in argument order. Shared data keys compare their
saved representations, including type and precision; conflicts name both
files and identical repetitions retain the first loaded object. A run embeds the same text (design D14): a `TrackingTask` built from
a `Lattice` or a `Machine`, and a `StrongStrongTask` built from two lattices
or a machine, write `machine_toml(machine)` into their run artifact once per
distinct text under `/machine_snapshots/<sha256>`, with the digest (taken
over the text's bytes) in each `/execution` ledger row's `machine_sha256`
(R9, 2026-11-26; the 2026-11-25 layout kept the text in every row and still
reads) and the bulk tables under `/machine_tables`, so `read(out,
:machine)` is the text of the last `execute!` (or of `slot = n`) and
`read_machine(out)` the machine rebuilt from the artifact alone; a
tuple-built task records `""` and both readers refuse by name with the
lattice spelling as the remedy; `RunArtifact(path; machine_snapshot =
false)` switches the embedding off, and the readers then refuse by name
saying so. The shipped strong-strong example writes
`result/<seed>/<case_name>.machine.toml` beside its artifact.

```julia
write_machine("result/eic.machine.toml", eic)      # the data form; eic.machine.tables.h5 beside it when the machine holds a table
eic2 = read_machine("result/eic.machine.toml")      # == eic, the file's knobs declared in the process
text = machine_toml(eic)                            # the same text, no file; parse_machine(text) reads it
out  = TaskOutput("result/42/pic_hcc.h5")
read(out, :machine) == text                         # a run built from `eic` carries its description
read_machine(out) == eic                            # the run's machine, from the artifact alone
```

**Derive A Lattice** (stage 5; record
`docs/history/machine_description_stage5_2026_11_25.md`; design D11).
`with_overrides(lattice, selector => (param = value, ...), ...)` is the
third variation route beside knobs (numbers that move) and placement
overrides written in place (`entry.k = v`): it copies the source lattice's
placements, as `BeamLine(; entries)` copies them, applies every pair's
overrides to every placement its selector matches, and returns a NEW
`Lattice` with the source's knob roots and numeric type, both
construction tripwires run again; the source lattice, its line and its
module are untouched, so the pristine lattice and the variant coexist in
one process, and the variant's snapshot shows the overrides as placement
data (`{ ref = "QF", path = "...", overrides = { kn = [...] } }`). A
selector is anything `find_entries` takes: `sel"ARC1/QF[*]"`, a `String`
parsed as one, a `Regex` against the rendered path, a tag `Symbol`, a spec
or friendly-constructor `Type` (`QuadrupoleSpec`), or a predicate
`LineEntry -> Bool`; the right-hand side is a `NamedTuple` or a
`Dict{Symbol}` of parameter => value (a number, a knob expression, a tuple,
a rule object); later pairs win on the same placement and key, and an
override the source placement already carries is replaced. Every key
passes the one guard list every override route runs (an assignment
`entry.k = v`, `with_overrides`, the snapshot reader's member overrides and
a hand-built `LineEntry`; each refusal carries its route's location): a
folded named strength
(`k1`: write `kn`), a line placement's structure or length, an element
placement's `name` (its provenance path, built from the element's own
`name`: name the element, or place a spec of its own), an invalid
`misalign_convention` or patch `convention` (the Symbol `:bmad` or
`:madx`), an invalid radiation `tracking_method`, a key on an in-line hook placement, and a key the
placement's kind does not declare
(`L` on a marker, a misspelling: the snapshot's own table of a kind's keys)
are refused by name with the remedy, as are a selector matching no
placement (with the selector and the lattice's paths), a call with no pair
at all and an empty table (a variant that changed nothing is a study that
measured nothing); the derived route bumps no spec epoch, since nothing
shared is mutated. Selection follows full paths inside retained lines and
copies only changed branches, so changing `RING/FODO[2]/QF` leaves the first
cell and its shared definition intact. A selector matching an enclosing
line applies there once; it does not also apply to that line's descendants.
The machine form
`with_overrides(machine, :ESR, pairs...)` replaces the named lattice by its
variant (the lattice keeps its name, the machine's key) and returns a new
`Machine` with the other lattices as they are, the shared roots kept and
an outer copy of saved data;
an unknown name is refused listing the keys. Since the stage-5 neighbour
audit (`docs/history/audit_machine_description_2026_11_25.md`) the
in-place route refuses the same two classes the derived route refuses (a
key on a hook or collision-marker placement, an undeclared key) and the
snapshot's writer and reader refuse them too, so the four routes to one
override table agree. Since plan step 6 (the owner's answer 9 of 2026-12-07)
the declared-key rule is one guard of the list every route runs, a hand-built
`LineEntry` included, on the refusing side: a key outside the kind's declared
keys is refused on a placement even where the spec stores it as metadata
(`set_param!`), which the in-place route took until then; such metadata goes
on the spec, which every placement reads.

```julia
dba_trim = with_overrides(lattice, sel"DBA_RING/QF[2]" => (kn = (0.0, 1.52),))   # one magnet of a family
scan     = [with_overrides(lattice, QuadrupoleSpec => (nst = n,); name = "DBA_nst$n") for n in (2, 4, 8)]
eic_var  = with_overrides(eic, :ESR, :crab => (phase = (WhiteNoise(1e-5; rng_id = 11), 0.0, 0.0),))
lattice == dba_trim                                  # false; the source lattice and its line are untouched
write_machine("result/dba_trim.machine.toml", dba_trim)   # the QF[2] member carries `overrides = { kn = [0.0, 1.52] }`
```

**Apply An Overlay** (plan step 9 part (c); design
`docs/design/machine_description.md`, the addendum after D18, item (b)). An
overlay file is a small TOML scenario applied on a base machine through
`with_overrides` and the knobs: `overlay = 1` (the format), `name`
(required, recorded), optional `machine` (another machine is refused by
name) and `description`, a `[knobs]` table of values for knobs the machine
already declares (by the full dotted path; a number, or the snapshot's typed
spelling `{ type = "Int", value = 6 }`), and `[[overrides]]` entries in
order, each with `lattice` (required when the machine holds more than one),
exactly one of `path` (a selector), `tag` and `kind`, and `set`, a table of
parameter = value read by the snapshot's value rules (the placement's kind
hint and precision, so `kn = [0.0, 1.52]` is the tuple a snapshot member
holds and `{ expr = "..." }` a knob expression). `read_overlay(path)` and
`parse_overlay(text; source)` return a `MachineOverlay` checked for its
format, every malformed key refused by name with its key path;
`apply_overlay(machine, overlay_or_path)` returns the derived machine. Every
check runs first: the machine's name; each knob declared under the
machine's knob roots, independent (an overlay moves values, it does not
define knobs) and given a finite number of its declared type; each override
entry decoded and built through `with_overrides`, so its guard list, its
unmatched-selector and unknown-lattice refusals and its empty-table refusal
run by construction. Then the knobs are set through `set_knob!` (they are
process-global: the source machine moves too, as with a hand `set_knob!`),
and the derived machine is returned with `data[:overlays]`, the source's
record with this overlay's `(name, machine, description, source, sha256,
text)` appended. A refused overlay leaves the machine, its lattices and the
knob table as they were; an overlay with no knob value and no override is
refused by name, and so is a `Lattice` (no saved data: apply it on
`Machine(lattice)`). The key `data[:overlays]` is reserved: any other shape,
a digest that is not its text's, or a text that is not an overlay naming the
record's name is refused by name on every route into a `Machine`, the
snapshot reader included. Every run artifact that embeds the derived machine
records the overlays (`TrackingTask(derived[:HSR]; machine = derived)`); a
task given only the lattice records the knob values and the overrides as
placement data, not the overlay. There is no overlay writer: the derived
machine's snapshot is the full record, and `machine_diff(base, derived)`
lists the overrides and the record (the knob values too when `base` is a
snapshot file written before the overlay; two in-memory machines read one
knob table).

```julia
derived = apply_overlay(eic, "scenarios/low_beta_ip6.toml")
derived.data[:overlays][end].name                  # "low_beta_ip6"
task = TrackingTask(derived[:HSR]; machine = derived, artifact = RunArtifact("result/run.h5"))
machine_diff(eic, derived)                         # the overrides and the record
```

Optional nesting and saved data (design
[`machine_description_composition.md`](design/machine_description_composition.md)):

```julia
@elements begin
    QF = quadrupole(L=0.2, k1=1.0)
    QD = quadrupole(L=0.2, k1=-1.0)
    D = drift(L=1.0)
    FODO = line(QF, D, QD, D)
    RING = line(FODO, FODO; expand=false)
end
lattice = Lattice(RING)
model = Machine(lattice; data=(
    design_references=Dict{Symbol,Any}(:RING => ref),   # the design reference, saved data (stage 4C)
    ip_optics=LinearOptics(; beta=(0.8, 0.072, 90.9)),
    weak_beam=(npart=6.881e10, emit=(1e-8, 1e-9, 4e-5), cutoff=5.0),
    calculation=(label="user-selected old result", values=[1.0, 2.0]),
))
write_machine("result/ring.toml", model)
loaded = read_machine("result/ring.toml")
beam = Beam(N, policy; reference=loaded.data[:design_references][:RING],
    optics=loaded.data[:ip_optics], loaded.data[:weak_beam]..., rng_id=1)
println(line_tree(loaded))
placement_table(loaded)             # leaf paths, nested indices, s, L, tags, overrides
find_placements(loaded, QuadrupoleSpec)
variant = with_overrides(loaded, :RING, "RING/FODO[2]/QF" => (kn=(0.0, 1.05),))
machine_diff(loaded, variant)        # ordered changes; path inputs compare saved knobs
```

`expand=true` remains the default. `expand=false` retains and shares child
line definitions, including in `@elements` and `repeat(cell, n; expand=false)`.
A `nothing` among a line's children, at any depth of their tuples and vectors,
is omitted before any path is assigned (API migration stage 2, "The top line
owns the name" above), and a `Lattice` or a `Machine` child is refused by name.
Tasks expand state-free structure when admitted; assemblies with physical
state retain their composite map. Retained nesting adds no particle-kernel
work. A task fixes its assembly boundaries at admission: adding assembly
state to a formerly structural retained occurrence requires a new task and
is refused by the existing task. Replacing retained line entries also
requires rebuilding; raw container edits and concurrent mutation are outside
the admission contract. Leaf overrides and existing physical
assemblies keep their normal epoch-driven recompilation. `reverse` follows
structural children recursively and keeps physical assemblies as units.
Construction expansion acts at one insertion level, respecting explicitly
retained definitions inside a child; tasks resolve all structural levels.
`find_entries` keeps its existing direct-index API; use
`find_placements` for recursive full occurrence paths.

Saved values support typed scalars, symbols, tuples, named tuples, arrays,
dictionaries (including ordinary keys called `type` or `kind`), `nothing`,
and `LinearOptics` records. Bulk floating arrays use the verified sidecar.
Register other types with
`register_machine_data_type!(T; name="StableNameV1", encode, decode)` before
reading them. Registrations cannot override built-in primitive handling.
Registered custom containers take precedence over the generic array/dictionary
codec. Generic containers save their contents and declared item types; a
custom codec also retains its wrapper type and additional fields. The
callbacks exchange supported saved values; decoding never
evaluates Julia code. Unknown types, unsupported functions and reference
cycles are refused with a data path. Define ordinary Julia equality/hash for
a custom type when whole-machine equality is wanted. Built-in optics compare
by saved fields, including BigFloat values; `machine_diff` compares
its saved representation. Changes to data are captured at each artifact
execution window, including when the collection becomes empty.

The complete runnable precedent is
[`examples/machine_description.jl`](../examples/machine_description.jl), with
its [standalone output](../examples/machine_description.toml) and
[split manifest](../examples/machine_description_bundle.toml).

## Fixed Particle Tunes

`Linear6DSpec` accepts `particle_tunes` in its optics form. For example,
`particle_tunes=(nux=measured_nux,)` assigns one horizontal tune per global
particle and retains the nominal `dmu/(2pi)` values in the other planes.
Any nonempty subset of `nux`, `nuy`, and `nuz` is supported. Each named value
may be a finite scalar, a global-length array, a six-argument coordinate
function, or `TuneDistribution(d)`. `TuneFunction(f; planes=...)` and
`TuneDistribution(d; planes=...)` supply joint sources over a named subset;
a tuple of disjoint declarations can combine a joint pair and the third plane.

```julia
?Linear6DSpec
?ParticleLinear6D
?TuneFunction
?TuneDistribution
?TuneHistogram
?clear_particle_tunes!
?particle_tune_tables
```

A function receives physical `(x, px, y, py, z, pz)` at the element entrance,
after upstream maps and before linear normalization. A distribution implements
`rand(rng, distribution)` using the supplied RNG; no additional distribution
package is required. `TuneHistogram(edges, weights)` treats weights as bin
masses and samples uniformly within the selected bin. Sources assign signed
absolute tunes, not offsets. First passage binds the table, and continuation,
cache rebuilding and coordinate reset retain it. `clear_particle_tunes!`
requests a fresh preparation epoch without moving coordinates or clearing a
saved reset reference. `particle_tune_tables` returns independent host copies
of local labels, placement identities, global shard ranges and preparation
provenance; MPI callers must retain global index correspondence when reusing
those arrays.

The compiled `ParticleLinear6D` keeps tunes and cached rotations on the beam's
CPU or CUDA backend. The active form supports Float32/Float64 `TrackingTask`
tracking, including the CPU multi-process policy. First-version restrictions
are explicit: no arbitrary-matrix form, scalar/contextless tracking,
StrongStrongTask, nontrivial placement wraps, kept-whole nested placement, or
arbitrary action hooks. Coordinate functions require a finite entrance
ensemble; arrays and distributions assign labels even to lost slots. An
active particle-tune map has no unique matrix or Twiss analysis; construct an
ordinary optics-form `Linear6DSpec` from a selected stored triple to analyze
that particle's fixed map. See the [reviewed design](design/particle_tunes.md)
for transaction boundaries, random-stream semantics and validation.

`runtime_type(spec, method)` selects the configured runtime, while a type-level
query returns the default. `runtime_variants(query, method)` and
`runtime_examples(query)` enumerate declared variants and representative specs
from the same metadata used by the registry and validator.

## Repeated Noise Trials

Put `PhaseSpaceResetSpec()` first in a `TrackingTask` line to capture each
particle's initial coordinates once and restore them before subsequent turns.
Noise still follows the absolute turn. CPU/CUDA snapshots stay on their own
backend, and MPI ranks retain their own shards. Record the response after the
physical lattice. One reset per task is supported, with `loss_report=true`.

```julia
?PhaseSpaceResetSpec
?clear_phase_space_reset!
?phase_space_reset_summary
```

The summary contains bounded totals for the latest execution window and its
last trial; `clear_phase_space_reset!` explicitly rearms capture without
rewinding turns or RNG streams. An artifact writes each trial under
`read(TaskOutput(path), :reset_trials; name="reset")` and repeated aperture
events under `:reset_losses`. Use `RunArtifact(path; append=true)` to retain
earlier execution windows; replay replaces rows at or beyond its starting
turn. These are trial outcomes, distinct from the
permanent-loss `/losses` product. Detailed lifecycle, restrictions and the
independent tracking oracle are in [the design note](design/phase_space_reset.md).

## Particle Loss

A non-finite coordinate means a **bug** by default, and every solver chokepoint
fails fast on one. `allow_lost_particles` is the scoped opt-out that reinterprets
it as a *lost particle*: reductions skip the particle and divide by the live
count instead of stopping the run. A particle is live only when all six
coordinates are finite.

```julia
?allow_lost_particles
?is_live
?count_live
?count_dead
```

An `ApertureSpec` is the element that loses particles deliberately: it kills what
is outside its acceptance by marking all six coordinates non-finite, counts what
it killed, and — when given a record — logs the pre-kill coordinates so a loss is
still interpretable after the particle is gone. Loss position is resolved only to
where you place apertures, so guard both faces of a magnet with two of them.

`loss_summary` reports the beam-wide dead count and the aperture-attributed total
separately. The gap between them is particles that went non-finite with no
aperture responsible, which is the diagnostic that keeps a numerical blowup
distinguishable from collimation. A `TrackingTask` holds one loss record
(`loss_record(task)`, `loss_summary(beam, task)`); a `StrongStrongTask` holds
one per beam (`loss_record(task, 1)`, `loss_record(task, 2)`;
`loss_summary(beam, task)` reconciles the beam it is handed, identified by its
storage, or `loss_summary(beam, task, which)`), and writes each beam's
accounting into its artifact's `/losses/beam_<i>` group
(`read(TaskOutput(path), :losses).beam_1`). Both task kinds take
`loss_report` (default `true`): once per `execute!` the loss accounting is
reconciled (one `O(N)` non-finite reduction per beam, not per turn; on the
device for a CUDA beam, one integer back) and reported -- silent when nothing
was lost; console-quiet with an artifact attached, the summary then in
`/losses` (`/losses/beam_<i>`) for a line with an aperture (an aperture-free
line keeps no loss record, so with an artifact its losses reach you only
through the warning below); a short summary on `stdout` otherwise, per aperture (a strong-strong
task's lines labelled `beam <i>:`); and a warning whenever particles went
non-finite with no aperture responsible (`unattributed != 0`). A strong-strong
task reconciles BOTH beams, aperture or not, as the `TrackingTask` reconciles
its line (since 2026-12-06; before, only a beam whose line carried an aperture
was reconciled, so an aperture-free run that lost particles under
`allow_lost_particles` printed nothing). `loss_report = false` skips the
reduction and with it the detection (no warning, no summary; the per-particle
loss rows are still written); a value that is not a `Bool` is refused by name.
The task's output receipt (`:tracking_output`, `:strong_strong_output`) carries
the switch.

```julia
?ApertureSpec
?LossRecord
?loss_records
?loss_counts
?loss_summary
?write_loss_record
?read_loss_record
```

## Numerical Math Helpers

Use Julia help:

```julia
?counter_philox4x32
?set_global_rng!
?global_rng_seed
?global_rng_method
?global_rng_method_code
?next_rng_id!
?claim_rng_id!
?reset_rng_id_counter!
?octopus_normal
?counter_uint64
?counter_uniform01
?counter_normal_pair
?counter_normal
?splitmix_uint64
?splitmix_uniform01
?splitmix_normal_pair
?splitmix_normal
?faddeeva_w
?faddeeva_w_approx_reim
```

The Faddeeva function: since 2026-12-11 `faddeeva_w` of a `Float64` or
`Float32` argument (real or complex) evaluates the same scalar algorithm as the
CUDA kernels, `faddeeva_w_upper_reim` (with the reflection
`w(z) = 2 exp(-z^2) - w(-z)` below the real axis, `faddeeva_w_approx_reim`):
Weideman's rational form at N = 40 inside Johnson's continued fraction, within
7 eps of the exact w in Float64 on the grids its docstring names; a `Float32`
argument takes its own algorithm in Float32 arithmetic, with no Float64 operation
above the real axis (below it the reflection takes each backend's exp, sin and
cos: the device's Float32 sin and cos hold two double multiplies, and the device
differs from the host by up to 2 ulps of |w| there)
(since 2026-12-12: Weideman's form at N = 22 and the asymptotic series, in
double-word Float32 where the rounding is made; within 0.5 eps of Float32 above
the real axis, as the Float64 evaluation rounded that it replaced, at the cost of
a Float32 kernel rather than an FP64 one on the GPU; below the real axis, outside
the strong beam's domain, the reflection in Float32 reads up to 36 eps where the
Float64 evaluation read 0.49). Before, `faddeeva_w` of a float was SpecialFunctions' `erfcx(-im*z)`
(within 146 eps) and `faddeeva_w_upper_reim`, `faddeeva_w_approx_reim` and
`faddeeva_w_approx` the N = 32 Weideman form (within 1393 eps); the names, the
argument and return types are unchanged. A `Complex{BigFloat}` argument takes
the 256-bit method; any other number type is still `erfcx(-im*z)`.

Implementation details that are expected to evolve are summarized in
`docs/current_runtime.md`.

## Analyses

### Ring integration accuracy

Use [the ring example](../examples/ring_integration.jl) to compare a
static Float64 line with a copy whose curved magnets carry their normal
dipole kicks in the exact sector map. Supply a finite host `Phase6DRep`.
The analysis preserves the particles and the original line.

```julia
result = analyze(RingIntegrationAnalysis(turns=1000), line, particles)
result.survival, result.candidate.first_loss, result.reference.first_loss
result.candidate.tune_status, result.reference.tune_status
result.tune_shift === nothing || println(result.tune_shift ./ (2pi))
```

Check both arms. A loss in the reference leaves the cause of a loss in
the candidate open. A gradient still needs a step-count scan on the
reference. Tunes are local to each periodic orbit and use Twiss mode
ordering. The difference is wrapped in radians per turn. Inspect
`result.candidate.optics` for heuristic RF labels. Tracking and optics
use the same bare compiled line, so RF cavities omit the velocity slip
of a survey-bound tracking task. See `?RingIntegrationAnalysis` and
`?RingIntegrationResult` for the supported maps and unavailable results.

### Twiss and dispersion

The first analysis: coupled Twiss and canonical dispersion from a one-turn
matrix (design note in `docs/design/twiss_dispersion_analysis.md`, theory in
`docs/theory/twiss_dispersion.md`). The analysis object carries the public
options; `analyze` consumes a real symplectic 4x4 or 6x6 matrix, a
`LinearizedMap`, or anything `one_turn_matrix` accepts, and returns a
`TwissDispersionResult` whose undetermined quantities are `Determined` values.

```julia
analysis = TwissDispersionAnalysis()                 # defaults; keywords validate
analysis = TwissDispersionAnalysis(strict=false, closed_orbit=:warn)
result = analyze(analysis, M)                        # bare 4x4 or 6x6 matrix
result = analyze(analysis, lm)                       # lm::LinearizedMap
result = analyze(analysis, line; method=ComplexStepLinearization(), point=ntuple(_ -> 0.0, 6))
lm = one_turn_matrix(line; method=ComplexStepLinearization())
configuration_report(result)                         # which option each branch read
```

For three resolved modes the default is sequential. Request a joint
signed-area ranking with the following analysis.

```julia
a = TwissDispersionAnalysis(mode_assignment=:global_signed_area)
r = analyze(a, M6)
if is_determined(r.dispersion.labels)
    labels = determined_value(r.dispersion.labels)
    labels.longitudinal_tie, labels.transverse_tie
    labels.assignment.winner, labels.assignment.score_gap, labels.assignment.scores
end
```

The winning permutation maps x, y and z to rows of `labels.signed_areas`.
An explicit `longitudinal_mode` index or tune fixes the longitudinal plane
when resolved. Automatic choices are heuristic. Check the spectral status,
selected plane and projection conditioning independently in
`r.diagnostics.longitudinal_selection`. The [assignment study](theory/coupled_6d_assignment.md)
explains the two margins and the [continuation study](theory/coupled_6d_continuation.md)
shows where local and continued labels disagree.

Use Julia help:

```julia
?TwissDispersionAnalysis
?analyze
?analysis_option_schema
?TwissDispersionResult
?configuration_report
?matched_covariance
?normal_mode
?NormalMode
?linear_optics
?dispersion_interval
?Determined
?UndeterminedQuantityError
?OpticsAnalysisError
?ANALYSIS_STATUSES
?one_turn_matrix
```

`linear_optics(result; frame=:ring)` closes the loop between the analysis and
the constructors: the periodic optics of the analysed 6x6 map as a
`LinearOptics` point in the caller's coordinates (the Edwards-Teng `R` and
`form` the analysis presents, the eigenmode Twiss of that form, the canonical
dispersion, the longitudinal mode's Twiss), so that
`Linear6DSpec(o, advance_phase(o, result.physical.tunes))` rebuilds a map with
the analysed optics and `Beam(N, policy; optics=o, emit=...)` is matched to it.
A 6D assignment orders the physical eigenplanes before separation.
In the separated frame the larger x-area can belong to either mode.
The preferred Edwards–Teng form follows the admissible area weights.
The 4D and coasting conventions are unchanged.

A certified dispersion carries its stated error: `result.physical.graph_error`
and `result.physical.eta_error` bound, component by component in the caller's
units, how far the reported graph and `eta` can be from the invariant ones
given the primary route's (I1) acceptance floor (theory note, Section 8.9), and
each certified route of `result.dispersion.routes` reports its own
`graph_error` in scaled coordinates. A dispersion below its stated error is
certified but not resolved (a dispersion-suppressed point); the bound is the
acceptance's guarantee, not an estimate of the route's actual error, which is
usually many decades smaller. The bounds are valid, not first-order
estimates: the route's is the Newton-Kantorovich radius of the quadratic
invariance residual, between the first-order `e_D` and `2 e_D`, and where its
condition `2 ||M_lr||_2 e_D / sigma_min(J_D) <= 1/2` fails no number is
stated: `graph_error` and `eta_error` are unavailable with
`:error_not_bounded` (`:singular_coefficient` before plan step 7) and a detail
naming the condition (for example the coasting-like weak cavity
`M[6, 5] = -1e-6`, whose dispersion is certified but whose first-order error
was 9e-4 to 149 in scaled units). `result.physical.h_error` is the same
guarantee for `h`. Read them with `is_determined` before `determined_value`.

Beside the guarantee each certified route reports `graph_error_aposteriori`,
the same radius at its graph's ACTUAL residual (theory note, Section 8.10), and
`result.physical.graph_error_aposteriori`, `eta_error_aposteriori` and
`h_error_aposteriori` carry it to the caller's units with the roundoff of the
reported values: a bound on the distance from the reported value to the exact
one of the map as given. Where the route did better than its floor it is
decades below the guarantee (at the dispersion-suppressed point of the theory
note, about 1e-14 m against 3.0e-10 m); it exists where the guarantee does not,
formed through another certified route when the primary's own condition fails
(the weak cavity above: about 5e-7 m, and its eta is in fact 2.5e-7 m off,
although its residual is at roundoff). On a coasting map the guarantee fields
are `:coasting_structure` (no floor judges the (D24) solve) and the
a-posteriori fields are its stated error; `zeta = 0` and `h = 1` there exactly.

## Validation

The package regression suite runs at CI settings: plain `Pkg.test` at
`--threads=4` is the full gate and `lane=fast` is a development checkpoint.
The commands are in `AGENTS.md` (Verification Matrix).

The broader numerical studies and CPU/CUDA consistency checks remain separate
scripts under `validation/`.

Useful beam-beam checks:

```bash
julia --project=. validation/symplecticity_validation.jl
julia --project=. validation/high_energy_weakstrong_limit.jl
julia --project=. validation/soft_gaussian_pic_comparison.jl
```

Use Julia help:

```julia
?ContractResult
?ElementTrackingBackendConsistencyContract
?StrongStrongGaussianBackendConsistencyContract
?StrongStrongPICBackendConsistencyContract
?StrongStrongPICMultiProcessConsistencyContract
?PublicConfigurationEffectivenessContract
?AnalysisOptionEffectivenessContract
?TwissDispersionIdentityContract
?TwissExternalReferenceContract
?SymplecticityContract
?HighEnergyWeakStrongLimitContract
?CoherentModePhysicsContract
?validate
?turn_timings
?run_communicator
?max_turn_timings
```

After public element metadata changes:

```julia
validate_element_metadata()
write_registry_snapshot()
```

Run a relevant `TrackingTask` smoke test or executable example after changing
tracking behavior.
