# Element constructors, beam references and task interfaces

**Decision date: 2026-11-30. Status: implemented through stage 7 (2026-12-04);
the batch's full gate and push follow.** The owner requested this design note
first, with implementation in a later campaign; the implementation ran as the
staged campaign of 2026-12-01 to 2026-12-04 (the stage records
`api_migration_*` under `docs/history/`), and the rulings sections at the end
of this note record the decisions taken during it. The
[implementation row](../todo.md) closes with the batch. The
[design review](../history/audit_api_reference_and_task_design_2026_11_30.md)
records the source investigation and the checks of the documentation batch.
The interface examples below were written as proposals before the
implementation; where a ruling changed a spelling, the ruling governs and the
stage records show the landed form.

The changes make construction consistent, give a live beam one authoritative
reference, and make tasks select their lattices explicitly. They must preserve
the existing weak-strong and strong-strong calculations and their performance.
Reuse `TurnModulated` for turn-dependent preparation; reserve knobs for
retuning between `execute!` calls. Do not introduce `ReferenceModulated`.

Two qualifications are essential. Moving the current flat-per-turn reference
change to a cavity is not automatically an API change. Also, current ramped
weak-strong execution derives kick scales from the beam's construction energy;
using the live energy changes those results even at the same turn boundary.
Stage 6 separates removing recompilation from either physics change. No
existing study silently acquires a different reference profile or kick scale.

## Decisions and their boundaries

| Subject | Decision |
|---|---|
| Element specs | A canonical keyword constructor per friendly spec, with positional and parametric conveniences forwarding through its normalization and validation. |
| Crab harmonics | Infer `N` from supplied harmonic collections when unambiguous; retain explicit `N` and numeric-type control. |
| Beam and radiation initialization | Recommend `optics` and `emit`; retire public `sigma` through an explicit migration. |
| Physical beam state | Retire stored `BeamParams`; put population on `Beam` and species/energy on its `ReferenceParticle`. |
| Reference mutation | Keep `ReferenceParticle` immutable; replace the reference field of a mutable `Beam` in coordination with tracking. |
| Reference ownership | Remove the separate reference field from `Lattice`; analyses accept an explicit reference when they need one. |
| Composition | Accept recursive `nothing` placeholders and remove them before placement and runtime construction. |
| Lattice identity | Derive the lattice name from its top-level `BeamLine`; normalize the constructor families below. |
| Default beams | Give `Lattice` an optional live `beam`, default `nothing`; resolve defaults on each execution. |
| Task selection | Select one lattice for tracking and two ordered lattices for strong-strong tracking; retire task constructors taking a `Machine`. |
| Turn dependence | Extend the existing `TurnModulated` preparation lifecycle, with ordered reference propagation where required. |

The implementation details below resolve consequences of these decisions.
They do not authorize different solver algorithms, loss conventions, slicing,
RF phase conventions, radiation laws, RNG keys, or default numerical accuracy.
The existing restrictions on unsupported ramp modes remain until independently
validated. In particular, strong-strong ramping and repeated accelerating
passes do not become supported merely by removing a guard.

## Stage 0 Establish the preservation baseline

Before editing executable code, freeze the implementation-start revision,
environment, driver hashes, configurations and observations. The investigation
for this note used `72ecc84`; a later campaign must measure its own starting
tree. Existing instruments are
[`benchmark_track_cpu.jl`](../../profiling/benchmark_track_cpu.jl),
[`benchmark_collide_cpu.jl`](../../profiling/benchmark_collide_cpu.jl),
[`machine_description_parity.jl`](../../profiling/machine_description_parity.jl)
and [`reference_ramp.jl`](../../validation/reference_ramp.jl). The first two
already exercise task-owned caches. The parity driver currently includes the
Machine-taking constructors to be retired; preserve a runnable old-tree arm
and change only the input spelling in its new-tree counterpart. (Since the API
cleanup of 2026-12-05 the live driver spells only the current forms; its
old-tree arms are the copies frozen under `../history/`, record
`../history/api_cleanup_2026_12_05.md`.)

Cover ordinary weak-strong tracking and every registered strong-strong solver,
using a registry-to-fixture coverage check. Include explicit and derived kick
scales, unequal beam sizes/species, loss masks, radiation, RF/crab noise,
coupled optics and non-default dispersion. Preserve both output-free tracking
and observer/artifact routes. Exercise Float32 and Float64, CPU at one and four
threads, CUDA, and supported MPI routes with unequal shards. Distinguish
ordinary fixed-reference runs from ramp tests.

Inventory accepted ramped beam-beam cases separately. The present frozen
weak-beam scale is a compatibility baseline, not a claim of physical
correctness. Quantify its correction and obtain a separate implementation
scope decision before replacing it; fixed-reference preservation cannot certify
that change. If unresolved, migrate the ordinary interfaces and keep the
legacy ramp route visibly isolated until its consumers can move together.

Record initial and final coordinates, physical population, reference values,
luminosity series, loss counts/attribution, random streams, absolute turns,
and the configuration the run actually consumed. Compare compiled operations
as well as executed results. Same-backend deterministic fixtures first compare
digests exactly. Arithmetic that genuinely changes association or input
conversion needs a measured, justified tolerance in the existing physics
contracts; do not relax one to accommodate an unexplained API regression.
CUDA PIC comparisons also need unchanged-code repetitions to measure atomic
noise; a nonzero control floor is not itself a passing tolerance.

Time initial preparation and warm execution separately, with CPU allocations,
device transfers/launches and cache growth. Include short heterogeneous lines,
the 128/129-operation host-plan boundary and a machine-sized line; the current
large-line update has a host allocation path, so zero allocation is not a
universal baseline. Use warm repeated executions, restored identical state,
fixed core/memory placement, interleaved old/new arms and raw repetitions.
Choose sample sizes and an uncertainty criterion from unchanged-code controls
before judging the new tree. Any unresolved slowdown blocks a preservation
claim; an overlapping range alone does not explain a shifted median.

**Stage acceptance:** baseline instruments execute, their defect controls can
fail, the fast lane passes, and a neighbouring audit checks that the fixtures
reach the real task consumers, cache paths and recorded configurations. Commit
the reproducible drivers and measured evidence locally. This stage makes no
speedup claim.

## Stage 1 Normalize element constructors

The canonical surface is `FriendlySpec(; all_physics_keywords...)`.
Positional conveniences and `{T}` or `{N,T}` forms forward to the same builder.
This is a shared construction rule, not a universal unchecked `kwargs` to
`Dict` constructor: each kind still owns its exclusivity, units, required
parameters, inference and knob-expression checks. Keep the flexible
`ElementSpec{kind}` layer and runtime constructors distinct from the friendly
spec layer. Direct runtime constructors need forwarding only where their
documented convenience surface promises it.

For example, the intended spec forms include:

```julia
ThinCrabCavitySpec(; frequency=f, strengthX=(s1, s2))
ThinCrabCavitySpec(f; strengthX=(s1, s2))
ThinCrabCavitySpec{2}(; frequency=f, strengthX=(s1, s2))
ThinCrabCavitySpec{2,Float32}(f; strengthX=(s1, s2))
ThinCrabCavitySpec(; frequency=f, N=2, numeric_type=Float32)
```

Infer the harmonic count from all supplied nonempty `strengthX`, `strengthY`,
`phase`, `phase_noise` and `strength_noise` collections. Their lengths must
agree, and must agree with an explicit `N`. Omitted or empty collections retain
their existing zero/inactive-fill meaning. If none determines a length, require
`N`; do not guess from a scalar frequency. Validate the count without lossy
integer conversion or Bool acceptance, retaining explicit `N=0` as an identity
cavity. Materialize an inferred `N` in the normalized spec; raw-spec schema
requirements still apply before compilation. Keep existing noise-slot bounds and
bare-`nothing` noise-keyword rules: a composition placeholder is a different
API from an inactive noise slot.

Preserve the Float64 promotion floor on untyped constructors and deliberate
typed narrowing, including complex/dual propagation and knob resolution at
compile. Derivation from a template and TOML reconstruction must reach the
same normalization without reassigning stochastic stream IDs.

**Stage acceptance:** registry-derived keyword/positional/template round trips,
inferred and explicit harmonic cases, invalid lengths/counts, precision and
knob controls; `validate_element_metadata()`, both `element_help` forms and
the generated snapshot. Run the fast lane, then audit sibling constructor
families, registration order, raw-spec compilation and the serializer. Commit
locally after any audit corrections have been checked again.

## Stage 2 Normalize composition and lattice construction

### Omit nothing before assigning placements

Tuples, vectors and `BeamLine` children may recursively contain `nothing`.
Normalize at composition/admission, before occurrence counters, selectors,
survey, aperture IDs, observer slots, collision matching or compilation.
The surviving sequence must be identical to one authored without the holes.
Retain nested physical assemblies, placement overrides, tags, provenance and
the existing `expand` policy; omission is not permission to flatten them.
Preserve other currently accepted task inputs and their validation.

There is no runtime placeholder, launch or modulation slot. An all-`nothing`
sequence is empty and follows the existing empty-line/task rules. A placeholder
has no length: use a drift to retain physical length and a marker to retain an
addressable location. This rule does not turn other invalid objects into
silently omitted children.

### The top line owns the lattice name

Remove stored `Lattice.name`. Both `.name` and `name(lattice)` delegate to
`line_name(lattice.line)`, including reflection/display where applicable.
All construction paths use one builder and retain the current numeric-type and
knob-root checks. The following table is exhaustive by input category;
`children` may mix specs, lines, accepted hooks, recursive collections and
`nothing`. `opts` denotes lattice options, including `beam` after stage 5.

| Input form | Meaning |
|---|---|
| `Lattice(line; opts...)` | Adopt an existing `BeamLine`, its name and its line properties. |
| `Lattice(; line=line, opts...)` | Same adoption. |
| `Lattice("R", children...; opts...)` | Build a top-level `BeamLine("R", children...)`. |
| `Lattice("R", tuple_or_vector; opts...)` | Named composition, with recursive normalization. |
| `Lattice("R", one_element; opts...)` | Named one-element composition. |
| `Lattice("R", line; opts...)` | Named composition with that line as a child, following `expand`. |
| `Lattice("R", line1, line2; opts...)` | Named composition of lines. |
| `Lattice("R"; opts...)`, `Lattice("R", (); opts...)`, `Lattice("R", nothing; opts...)` | Named empty composition. |
| `Lattice(children...; name="R", opts...)` | Keyword-name counterpart, including one collection or line. |
| `Lattice(; name="R", line=input, opts...)` | Keyword-name composition of the supplied input. |
| `Lattice("R"; line=input, opts...)` | Forwarding named composition form; see the migration rule below. |
| `Lattice(; name="R", opts...)` | Keyword-only named empty composition. |

Without an explicit name, only a single `BeamLine` can supply identity.
Reject unnamed raw children, collections, `nothing` or no input; reject two
explicit names even when equal, positional children together with `line=`,
and another `Lattice` as a child (use its `.line`). Line-building options such
as `expand` and tags apply when building a line; the adoption forms preserve
the existing line and reject build-only requests. Unknown options remain loud.

An explicit name creates a composition; it never mutates or silently renames
an input line. This differs from the current `Lattice("R"; line=existing)`
record, which has two independent names and adopts `existing`. Migrate current
call sites that mean adoption to `Lattice(existing)` before changing that
method. Check path/observer IDs independently of coordinates: introducing a
parent may change addresses even when tracking is identical. A saved old
lattice whose name differs from its root line cannot preserve both as the
new identity; the versioned migration must require an explicit name/path choice
or refuse with that remedy. No silent root renaming on read.

`Machine` lookup, uniqueness checks, structural equality/hash, display,
`with_overrides`, includes, split exports and generated Julia all use the
delegated name. Because a line is mutable, a renamed root must be revalidated
before machine lookup/export and task admission; duplicate keys are an error.
A derived lattice changes a private top line when renaming, preserving the
source and its placement semantics. Structural changes to an admitted task
keep the existing explicit rebuild requirement.

**Stage acceptance:** execute holes-versus-omitted lines through both task
kinds and both backends; test empty/nested/retained physical lines, repeated
occurrences, selectors, survey, collisions, losses and artifact IDs. Exercise
every constructor category, refusal and snapshot migration, with alias controls
on source lines. Fast lane, then neighbouring audit of all line walkers,
Machine consumers, MAD-X emission and large-line admission; locally commit.

## Stage 3 Use emittance with optics

The recommended Gaussian interface becomes
`Beam(N, policy; reference=ref, npart=population, optics=o, emit=eps, ...)`.
The radiation interface uses the same `optics` and `emit` meanings:
`LumpedRadSpec(; damping_turns=tau, optics=o, emit=eps, ...)`.
Initial beam emittance and equilibrium radiation emittance remain independent
inputs; one need not equal the other.

Use the three geometric rms mode emittances in the decoupled coordinates of
`LinearOptics`, in the mode order it carries. They are neither normalized
emittances nor projected laboratory-plane sizes. The longitudinal value is the
rms phase-space area in the code's longitudinal pair, not an eV-second area;
document its units and convention beside the transverse components. Coupling,
alpha and canonical dispersion retain the existing normalizer. For its
decoupled position variance, `sigma[i]^2 = beta[i] * emit[i]`.

Store `emit` as the radiation spec input. Derive the existing excitation
amplitudes when optics and knobs are resolved; converting once to fixed
`sigma` in the friendly constructor would make a later beta override change
the equilibrium emittance. Keep damping factors, `expm1` evaluation, random
draws, stream IDs, transform order and method selection unchanged.

Finite nonnegative emittances are required; negative values are not an off
sentinel. Omitted radiation emittance preserves damping-only default behavior.
An explicit request for excitation needs emittance. Distinguish an omitted
`is_excitation` from an explicitly supplied `true` when implementing this rule;
otherwise changing the current default silently enables excitation or rejects
every old damping-only call. Method-specific inactive requests remain reported
under the existing metadata/effectiveness rules. An all-zero explicit emittance
is valid and is distinct from missing configuration.

Retire `sigma` in two steps: move documentation, examples and internal callers
to `emit`, with a visible compatibility warning and a pinned legacy path;
remove that path only in an explicitly recorded breaking release. Reject both
spellings together. Preserve the legacy path's numerical operations while it
exists: `sqrt(beta * (sigma^2 / beta))` need not recover the original floating
point `sigma` bitwise. Compare new spellings through unchanged runtime
coefficients where representable, and through justified covariance/excitation
agreement otherwise. This conversion is not permission to change RNG order.

The current omitted Gaussian scale produces unit decoupled position sizes,
not unit emittances. Preserve that default and its existing arithmetic during
this campaign; document the corresponding `emit[i] = 1 / beta[i]` rather than
changing the ensemble. Uniform and grid initialization retain physical bounds
and their refusal of inactive Gaussian transforms. Reorganize the Beam docstring
around reference/population, distribution, optics/emittance and policy, with
compatibility guidance separate from the main interface.

**Stage acceptance:** covariance against the optics normalizer, nonzero
coupling/dispersion and both forms, typed/default initialization, radiation
equilibrium and disabled components, invalid input before RNG/policy effects,
and unchanged weak-strong/strong-strong radiation fingerprints. Check parameter
metadata, effectiveness moves for mutually exclusive spellings and every
old-sigma caller. Fast lane, then neighbouring audit of the analysis-to-Beam-
to-radiation convention and CPU/CUDA twins; locally commit.

## Stage 4 Give the beam one authoritative reference

`ReferenceParticle` already derives `E0`, `p0c`, `gamma0`, `beta0`, `brho`
and `r0`. Keep it immutable and keep its single-input energy construction.
The classical-radius convention stays `RE * ME0 / mc2`; the existing charge
factors in beam-beam formulas remain outside `r0`.

Make `Beam` mutable with a replaceable numeric reference field. Structural
bindings, notably its representation, can remain fixed. Store `npart` on the
beam, with the existing distinction between physical population, global
macroparticle count and local shard length. Retain whether population was
explicitly given for derived-scale admission. No persistent second physical
record is kept as `BeamParams`. If a transitional `.params` view is needed,
derive it from the authoritative fields and deprecate it; never synchronize
two editable copies.

Reference replacement and coordinate normalization form one tracked state
transition. Preparation computes an outgoing reference without committing it;
tracking applies the matching map, and the executor advances the beam's
reference at the corresponding completed boundary. Observers/collisions must
see the reference belonging to their coordinates, including within a turn.
A bare field assignment is not a supported way to change the normalization
of existing particles. Energy programs keep charge and rest mass fixed;
changing species requires constructing a different beam. Validate programs
before any particle mutation, retain
the existing task admission guards, and define failure/continuation behavior
without claiming a partially executed turn is restartable.

Audit precision at the consumers. Today `BeamParams{T}` rounds physical inputs
to the coordinate type, while a beam's saved numeric reference is Float64.
Replacing `beam.params.E0` by `beam.reference.E0` can therefore change Float32
beam-beam arithmetic. Preserve the existing per-consumer conversions and
association, including the different weak-strong and strong-strong paths;
derived typed scalars or caches are allowed, independent sources of truth are
not. A future precision-policy change is separate work.

Coordinate-only beams may retain `reference=nothing`; consumers that need
physical factors require a valid explicit reference. The old zero/default or
partially specified `BeamParams` fixtures must be inventoried and migrated to
coordinate-only beams with explicit synthetic solver scales, or to valid
references. Do not invent a physical species to make them construct. Preserve
legacy admission behavior during compatibility; converting all old flat
beams into reference-built beams must not accidentally change the current
missing-population warning into an error.

Remove the stored `Lattice.reference` only after its consumers have another
input. Analysis of a matrix needs no beam; analysis/compilation requiring a
reference accepts it explicitly, for example the value of `beam.reference`.
No empty Beam is required. Turn-dependent analysis additionally selects the
absolute turn and entrance operating point, with deterministic nominal versus
realized-noise semantics stated explicitly. It must not mutate a live beam or
consume a different noise realization merely to inspect the optics.

Machine descriptions and imported MAD-X files still need reproducible design
inputs even without a live beam. Preserve such an entrance reference as
explicit named saved data or an explicit export result used by the caller;
it is a design snapshot, not a second current beam reference. Migrate TOML
versions, included/split files, `ReferenceRamp` serialization, generated Julia,
reference-knob root checks and analysis examples together. Keep the entered
energy key/expressions and precision. Old files must round-trip through an
explicit migration or fail with a remedy; silently dropping their reference
would destroy their physics context.

`Machine.data` does not currently have a `ReferenceParticle` codec. Add a
supported reconstructing representation and round-trip tests, including knob
expressions and root provenance, before using it for this migration. Do not
assume the existing arbitrary saved-data mechanism already serializes a
reference. The old TOML reference codec supplies the semantics to preserve.

Separate the reference definition from `Lattice.jl` so the dependency order can
be reference, Beam, then Lattice after their prerequisites. Today Lattice loads
before Beam; a typed live attachment cannot be added in place. Preserve the
single public module and check extensions, imports and serialized type names.

Run provenance distinguishes the input design reference, each run's initial
reference and its evolving current reference. An ordinary machine snapshot is
not a checkpoint of live particles. Reference comparisons for physics use
resolved values and stated tolerances, not the structural `==` that currently
distinguishes `E0` from an equivalent `p0c` input.

Stage 4 establishes this ownership for fixed-reference execution. Keep the
documented legacy ramp adapter until stage 6 migrates its normalization and
scale consumers together. Do not remove a storage path before its consumers
move, advertise a frozen legacy reference as current, or add an entrance check
that mistakes valid continued ramp coordinates for construction-energy
coordinates. The final single-reference contract activates with that migration.

**Stage acceptance:** every `BeamParams` and lattice-reference consumer found
by a full `src/` grep, bounded/grid/sharded/copy constructors, all solver scale
and loss formulas, initialization records, analysis, snapshots and MAD-X
output. Verify Float32/Float64 numbers and allocations against stage 0 before
changing turn timing. Fast lane, then neighbouring audit of reference and
population ownership across both task families, artifacts and MPI; locally
commit. Reference-evolving behavior belongs to stage 6.

## Stage 5 Attach default beams and select tasks explicitly

Add optional `lattice.beam`, initially `nothing`, as a live runtime attachment.
Make that slot replaceable on a mutable Lattice while retaining fixed
structural field bindings. Its type must admit both `nothing` and subsequent
Beam replacements; do not specialize an initially empty slot to `Nothing`.
Resolve the concrete beam before entering the existing typed execution kernel,
so the attachment's flexibility adds no per-particle dynamic dispatch.
Resolve it on each `execute!` call, in ordered source-lattice slots retained
by the task independently of any optional artifact Machine. An explicit beam
overrides that slot for this call without modifying the attachment. Repeated
calls continue mutating the selected beam; no implicit copy or reset occurs.
The attachment may be replaced between calls, never during an active call.

| Tracking execution | Resolved beam |
|---|---|
| `execute!(task)` or `execute!(task, nothing)` | Source lattice's attached beam. |
| `execute!(task, new_beam)` | `new_beam`. |

| Strong-strong execution | Resolved ordered pair |
|---|---|
| `execute!(task)` or `execute!(task, nothing, nothing)` | Both source lattice defaults. |
| `execute!(task, nothing, new_beam)` | First default, explicit second beam. |
| `execute!(task, new_beam, nothing)` | Explicit first beam, second default. |
| `execute!(task, new_beam1, new_beam2)` | Both explicit beams. |

An omitted trailing second argument, if exposed, has the same meaning as
`nothing`; it must not duplicate the first beam. Bare tuple/line tasks have no
lattice default and need explicit beams. Preserve their currently supported
explicit representation routes where no physical Beam context is required.

`StrongStrongTask(lattice, lattice)` is legal at construction, including when
the attachment is `nothing`. At execution resolve both beams first; then
reject a missing slot or the same Beam in both slots. Also reject two Beam
objects sharing any coordinate storage, including views; equality of numbers
is not aliasing. Two independent explicit beams through the same lattice are
valid. Diagnostics, losses and mutable runtime buffers remain per beam and
placement even when specs/lines are shared.

Perform these checks before advancing `next_turn`, changing coordinates or
references, rebinding loss owners, writing artifacts or successful-run
receipts. Validate backend, numeric type, reference requirements and sharding
after resolution, on the actual beams. Changing a beam does not reset the
task's absolute turn; use the existing explicit start/reset semantics, and
validate a new beam against the requested program position. Refresh beam-bound
caches and labels under their existing lifecycle, without regenerating an
unchanged stochastic program. Shared defaults across tasks mean shared mutable
state: overlapping executions on the same storage must be refused, with the
admission/release path tested, not left to a per-task guard alone.

Exclude live attachments from structural machine equality and ordinary TOML
snapshots; reading a description leaves `beam=nothing`. Saving selected beam
initialization data in `Machine.data` remains supported. A full live checkpoint
would need a separate explicit contract and is outside this campaign. A
derived lattice starts with `beam=nothing` unless the caller explicitly attaches
one; this avoids an unnoticed live-beam alias between study variants. An
unchanged lattice shared by two Machines remains the same live object.

Tasks select their lattice inputs directly:

```julia
TrackingTask(machine[:HSR]; options...)
StrongStrongTask(machine[:ESR], machine[:HSR]; options...)
StrongStrongTask(machine[:RING], machine[:RING]; options...)
```

Retire `TrackingTask(machine)`, `StrongStrongTask(machine)` and the redundant
`StrongStrongTask(machine, :A, :B)` convenience. Transitional diagnostics name
the explicit replacement; the final interface never chooses by Machine
cardinality or declaration order. Preserve explicitly selected Machine data
needed for artifact provenance separately from task selection. Analysis's
existing Machine convenience is not removed by this task-constructor decision.
(Landed: stage 5 retired these three spellings and the unlisted fourth, a
`Machine` given as a `StrongStrongTask` line, by deprecate-and-forward with
the `machine` provenance keyword, rulings 30 and 31; stage 7 removes them,
ruling 46.)

**Stage acceptance:** all execution-table cases for both tasks, default
replacement between calls, missing/identical/view-aliased beams, same-lattice
success, unequal beams and refusal without state/output mutation. Execute
old/new explicit-lattice paths through the solvers and compare artifacts,
cache allocation and turn continuation. Fast lane, then neighbouring audit of
all execute overloads, concurrency/admission, loss/tune/reset owners, Machine
provenance, examples and benchmark callers; locally commit.

## Stage 6 Reuse TurnModulated for reference-aware preparation

### One wrapper and an ordered host protocol

Extend `TurnModulated` with concrete rule payloads for deterministic programs
and reference-dependent quantities. Compose these with existing noise rules
inside one wrapper per runtime element. Spec fields express physical inputs
and dependencies; compilation chooses the wrapper automatically. Do not wrap
every static element or stack a separate reference wrapper around a noise
wrapper.

Conceptually, host preparation returns
`(realized_element, reference_out) = prepare(element, context, reference_in)`.
This notation describes the internal protocol, not a new exported API.
Most elements return the same reference. An accelerating RF model returns its
design exit reference; a reference-dependent Gaussian strong beam updates its
kick scale and returns the input reference. Strong-strong collisions consume
both locally current beam references. Keep the explicit `kbb`/`klum` override
semantics: a fixed override does not silently become reference-scaled.

Prepare deterministic nominal parameters and the design reference transition
before applying the existing noise offsets. Noise perturbs the particle map;
it does not redefine the synchronous reference unless a separately specified
physical model says so. Preserve RNG IDs, slots, absolute turns and exactly
one realization/record per occurrence. Derive each turn from its nominal
program and current reference, never by accumulating offsets on the previously
realized element. Shipped stateless absolute-turn rules
need no new state checkpoint; future stateful rules remain subject to the
existing separate restart decision.

The reference-dependent preparation is an ordered walk, not an independent
`map` over every element: a downstream operation uses the preceding exit
reference. Compile the dependency schedule once. Reuse static survey/geometry,
physics blocks, strong-beam slice/moment buffers and diagnostic owners. Update
only required scalar payloads and bounded scratch; do not traverse spec
dictionaries, retune knobs, grow a per-turn cache or recompile the whole line.
Preserve the small-line specialization and bounded large-line route. Host
rules and Beam objects never enter CUDA kernels; device adaptation must still
descend through misalignments, reference tilts and physical composite lines.

RF specs need to retain which inputs are physical voltage/frequency and which
are explicitly normalized strengths. The current voltage builder folds away
the voltage into strength. Preserve that distinction in metadata and
serialization before deriving new strengths from a changing reference;
reusing an old normalized strength with a new momentum changes the physical
voltage. Follow the existing ring-frequency/survey-slip binding as well as
the kick coefficient. Beam-beam scaling alone does not close this channel.

A new physical-input form obtains its reference from the executing Beam or an
explicit compile/analysis context and refuses a missing context by name.
Existing literal-reference and explicitly normalized-strength declarations
retain documented fixed-input semantics and compatibility checks; no silent
precedence rule chooses between conflicting references. Pure coordinate-map
tracking remains available for prepared maps that need no live Beam state.

### Preserve the existing model before changing a boundary

The [current ramp theory](../theory/reference_ramp.md) deliberately holds one
reference through the whole turn and re-references particles at its end.
Its normalized momentum change is
`px′=rho*px`, `py′=rho*py`, `1+delta′=rho*(1+delta)` with
`rho=p0c_in/p0c_out`. Replacing knob-driven recompilation by prepared runtime
parameters can preserve this exact placement and map. Implement and validate
that compatibility route first, including its final-window boundary step.
It updates the live Beam reference at the same boundary, so downstream scale
consumers can use the matching current energy. This last change is a separate
compatibility decision: today `_strong_beam_factors` reads frozen
`BeamParams.E0`, including on continued execution windows. Preserve the
existing ramped weak-strong output in the API-only route; activate corrected
live-energy scaling only with the separately measured correction and explicit
migration described in stage 0. The ownership switch must not hide that
difference as bookkeeping. Strong-strong ramping remains unsupported until
its own two-reference validation lands.

The desired accelerating-cavity route places the transition at the RF map
that changes the design energy. The existing `_acc_kick` already performs the
design-gain subtraction and momentum rescaling. It must not receive another
turn-boundary rescaling. Conversely, an ordinary ring cavity is a sinusoidal
kick with a fixed reference and velocity-slip binding; it is not made
accelerating just because voltage or phase is modulated. Ring and accelerating
cavity phase origins also differ (`sin` and `cos`).

Moving a normalization change across a downstream map `F` preserves physics
only when its replacement satisfies the corresponding conjugacy
`F_new = R * F_old * inv(R)`, with all physical field, timing and coordinate
conventions transformed consistently. Re-deriving a subset of strengths is
not that proof. The existing flat-turn approximation and a cavity-local
reference profile generally differ; the theory explicitly states the former's
normalization error after the cavity. Therefore cavity-local ring ramping is
a separately validated model extension, not an automatic migration of old
studies. Keep it deferred if equivalence cannot be established within the
owner's unchanged-results requirement. An existing single-pass accelerating
map may gain correct live-reference bookkeeping without changing its particle
map, provided every observer/downstream consumer sees the matching boundary.

**Stage acceptance:** first constant-program identity, then old/new flat-turn
ramp parity, split/continued-window equality, local RF gain/subtraction and
normalization checks, phase/noise separation, two-cavity ordering, reference-
dependent beam-beam factors and unchanged losses/luminosity conventions. Audit
end-of-window reference state separately from next-window preparation counts.
Check inactive paths, host/device wrapper descent, both strong-strong line
compilers and both scale directions. Measure steady time, allocations,
compilations and memory slope; run backend consistency, relevant symplecticity
or rescaled-map contracts and public-option effectiveness checks. Fast lane,
then neighbouring audit of all reference/turn consumers, recording nominals,
MPI admission and large-line fallback; locally commit only the verified scope.

## Stage 7 Complete migration and validate the final batch

Re-walk all retired symbols/constructor spellings across `src/`, `ext/`,
tests, examples, validation, profiling and documentation. Update source
docstrings, `public_api.md`, the generated registry snapshot and the docs index
when their actual implementations land. Keep old histories intact and mark
superseded decisions in the live design/ledger entries. The present note
supersedes the planned knob-recompilation direction and independent lattice
reference ownership; it does not claim they have already been removed. (Dated
at stage 7: stage 4C removed the lattice's stored reference, ruling 14 as
amended by 26 and 27; stage 6 replaced the per-step recompilation of a line
whose only reference consumers are prepared cavities by the prepared route,
ruling 37, the recompile route staying for every other consumer.)

Run the stage-0 numerical and performance comparisons on the completed tree,
through the new public interfaces, including attached-beam execution. No
unexplained weak-strong or strong-strong change is accepted. Keep tolerances,
working points and configurations with each comparison. A benchmark that
cannot establish non-regression remains unresolved even if the suite passes.

**Stage acceptance:** fast lane, followed by the final neighbouring audit and
any required corrections/checks, then a local commit. Run the full gate on the
final batch tree before pushing. CUDA must be active for changes reaching
device code, and MPI/backend scripts required by the changed surfaces must
execute. A skipped or unavailable check is reported and cannot count as a pass.

## The checkpoint and delivery rule for every stage

The dependency order is stage 0, then 1 and 2, then 3, 4, 5, 6 and 7. A stage
may contain smaller local commits, but no stage closes without its own fast
lane and subsequent targeted neighbouring audit. The audit reads sibling
consumers and reruns the stage's property there; a passing suite alone is not
an audit. Corrections trigger the affected targeted checks and a fresh fast
lane before that stage's closing commit. Commit reports, reproductions,
measurements, open TODO dispositions and reusable lessons with the work.

```bash
# Each stage, after its focused checks
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["lane=fast"], julia_args=["--threads=4"])'

# Final batch, after the stage audits and local commits
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

Run one suite at a time. Record the actual lanes, hardware, active backends,
testset results and every skip. Fast green permits the requested local commit;
it does not waive heavyweight checks. A failed final gate blocks the push;
correct within scope, re-audit, re-check and rerun it on the final tree.
Commit via `git commit -F <message-file>` and push without rewriting history
only after the implementation batch's final full gate is green. The present
design-note-only delivery follows the markdown-only fast-lane gate in
`AGENTS.md`; the implementation workflow above does not require a full gate
for this documentation batch.

### Owner ruling of 2026-12-01: the closing cadence after stage 0

Taken during the stage-0 closure, on the coordinator's assessment that the
numerical baseline is the part of stage 0 worth its cost while the timing
apparatus and a review-plus-two-lanes cycle for every one of seven stages
are not, and adopted by the owner in the same session:

1. Stages close in pairs that share one fast lane and one correction cycle:
   1 with 2, 3 with 4, 5 with 6; stage 7 closes alone. The pairs follow the
   dependency order above (stage 5 needs stage 4's include reordering, so 3
   and 5 cannot pair). Each stage of a pair keeps its own focused checks and
   its own independent reviewer at full scope, the two reviewers running in
   parallel after the pair's fast lane, so stages 4 and 6 lose nothing of
   their review. A stage may still carry its own local commit inside the
   pair; the pair's corrected tree gets the fresh fast lane.
2. Stage 7's performance comparison is one interleaved old/new run of the
   production fixtures (the frozen `benchmark_track_cpu.jl` and
   `benchmark_collide_cpu.jl` points through the existing-driver wrapper),
   old/new/new/old on one NUMA binding, judged for gross change: a median
   shift above 10% on any fixture blocks acceptance until diagnosed; a shift
   between the fixture's own interleaved spread and 10% is reported beside
   the numbers and does not block. The threshold sits above every
   same-source control band stage 0 measured (5.9% and 9.3% on its noisiest
   short-line point). The micro-fixture timing matrix (the 8/128/129/1024-
   operation lines) is no longer an acceptance input; its archived arms
   remain as records, and the calibrated-verdict procedure of
   `validation/api_migration_timing.py` is kept as a tool, not required.
3. Stage 0 closes with the corrections that bear on the stage-7 verdict (the
   instrument's policy assertion, the comparator's coverage and provenance,
   the CUDA-arm table, the stale statements); the review's remaining
   instrument items (a committed generator for the summary files, a derived
   symbol list in the existing-driver wrapper) become a `todo.md` row.

The numerical preservation checks of stages 0 and 7 are unchanged by this
ruling.

### Coordinator rulings at stage 2 (2026-12-02), on the plan's executed census

1. Rows 6 and 11 of the input-form table are narrowed by one case. An explicit
   name equal to the name of a SINGLE input line, `Lattice("R", L)` or
   `Lattice("R"; line=L)` with `line_name(L) == "R"`, is refused by name with
   the remedy `Lattice(L)` (adoption) and, for a deliberate same-name parent,
   `Lattice(BeamLine("R", L))`. Reason: that spelling is today's only public
   adoption idiom (394 of the 534 lattice constructions with a line that the
   stage-2 census logged in the suite, out of 537 census rows of which three
   are refusal probes without a line; the census data sits in the pair's
   evidence directory under `docs/history/`; every example;
   `docs/public_api.md`); read as the
   composition the table prescribes it would double every path to `R/R/...`
   silently, in code outside the repository too. Unequal names compose as the
   table says. The refusal is permanent, not transitional.
2. A `Lattice` or `Machine` given as a child is refused by name where children
   are admitted (`BeamLine`'s child appender and the task element tuples), not
   only by the `Lattice` builder, with the remedy `.line`.
3. The snapshot format is not bumped at stage 2: the reader refuses, in
   formats 1 and 2, a lattice table whose key differs from its root line's
   name, naming both remedies; stage 4 bumps the format once with the
   reference migration.
4. A derived lattice that renames keeps the source's path root (addresses,
   selectors and artifact ids unchanged); the rename changes the private top
   line's name only.
5. The stage-0 instruments that stage 7 runs on both trees keep one spelling
   that builds on the starting revision as well: a lattice is built through a
   helper that adopts the line when the adoption method exists and uses the
   old keyword form otherwise, the physics inputs identical, so the old-tree
   arms can be regenerated from `7e0b74a` with the final instrument version.

### Coordinator rulings at stages 3 and 4 (2026-12-02), on the plans

Written by the coordinator after the stage-3 and stage-4 plans (Part A, read-only:
the grep and parse inventories, no Octopus code run) and before the "go" for
stage 3. The plans' decision numbers are kept. Each ruling binds the pair's
implementation and its two reviewers; where a ruling conditions a recommendation,
the condition is part of the stage's acceptance.

**Stage 3.**

1. D3-1, D3-2 accepted: an omitted `is_excitation` is stored as absent (declared
   default `nothing`) and means "follow the emittance"; the deprecated `sigma` of the
   radiation element has no declared default, so it appears only where a caller wrote it.
2. D3-3 accepted: `Beam`'s `optics`, `emit` and `sigma` stay documented on `Beam` and
   outside the initialization option schema, so the `:beam_initialization` receipt and the
   stage-0 comparator's configuration check stay exact; the consumer-boundary test for the
   beam's `emit` is the covariance testset; the radiation element's `emit` carries its
   `ParamMeta` and its effectiveness test at the compiled excitation tuple.
3. D3-4, D3-5 accepted: `src/`, the examples and harnesses, the live documentation, the
   non-frozen validation and profiling scripts whose values round-trip bitwise, and the
   test sites whose subject is the size interface move to `emit` now; the remaining test
   sites (about 150) keep `sigma` under the once-per-process warning and are listed by file
   for stage 7 in the pair's record; the frozen stage-0 instruments keep `sigma`.
4. D3-6 accepted: the legacy `sigma` path admits exactly what it admits today and keeps
   its arithmetic; stage 3 adds refusals to `emit` only (the plan's G3-1, G3-2, G3-3 are
   in scope: every refused `emit` leaves the counter, the claim registry and the policy
   untouched).
5. D3-7 accepted and recorded as a reading of the design text: "retire `sigma`" names the
   Gaussian beam's and the radiation element's decoupled size; the strong beams' `sigma`
   is the rigid bunch's rms size, another quantity with no `LinearOptics` input today, and
   stays as it is.
6. D3-8, D3-10 accepted: a raw spec with `is_excitation = true` and no emittance is refused
   at compile; a `Bool` emittance entry is refused on both the beam and the element.
7. D3-9 accepted: the new tests go in `test/suite/emittance_interface.jl`.
8. D3-11 accepted with a condition: the eV s conversion of the longitudinal emittance is
   derived from the code's own longitudinal pair as the theory notes define it (whether
   the momentum-like coordinate is `dp/p0` or `dE/(p0 c)` decides a factor of `beta0`),
   the derivation stands beside the formula in the documentation, and a numerical check
   against a hand value pins it; no formula is documented before that check.
9. D3-12 accepted: one deprecation table for the whole campaign (the strong beam's
   spellings, the two `sigma` spellings, stage 4's `.params`) with one suite tripwire.

**Stage 4.**

10. D4-1, D4-2 accepted: `Beam{BTAG,REP}`; `npart` stored as `Float64` as given and
    converted to the coordinate type at each consumer (a derived typed scalar). The
    run-time census of step 4B-0 records the type of every flat input and every `npart`
    the suite and the validation scripts pass; any input whose two roundings could differ
    is listed in the record before the record changes, and the Float32 witness (V2) is the
    anti-vacuity arm: a `beam.reference.E0` substitution must fail it.
11. D4-3 accepted with its blast radius measured first: the flat triple builds the
    reference and the spelling `:flat` keeps the missing-population rule a warning; a
    partial or invalid flat set is refused by name before any effect, with both remedies.
    The one static partial site and every dynamic one the 4B-0 census finds are migrated to
    one of the two remedies, never to an invented species, and listed in the record.
12. D4-4, D4-5, D4-6 accepted: `.params` is a deprecated derived view (one visible warning
    per process, silent under the deprecation scope), `BeamParams` stays exported as the
    view's type; the representation-adopting `Beam(rep, policy_or_backend; reference,
    npart)` replaces the positional forms and the backend copy stays internal; a bare
    `beam.reference = x` is refused by name and stage 4 adds no transition function (the
    executor's transition is stage 6's).
13. D4-7, D4-8, D4-9, D4-10 accepted: `Lattice(...; reference = ...)` is refused by name
    with both remedies once the field is gone; design references are saved data under
    `data[:design_references][:NAME]`; a snapshot that carries lattice references is
    refused unless read with `migrate_references = true`, whose remedy names the keyword
    and says what the migration moves and where; the writer writes format 3 only. The
    example snapshots regenerated for the format are checked field by field against their
    predecessors in the record.
14. D4-11 NOT accepted as proposed. The ramp's run check guards that one knob is the
    reference of the line's cavities and of the ramp; the design keeps the existing task
    admission guards. The guard moves to the beam: for every beam of the task whose
    spelling is `:reference`, `beam.reference == ramp.reference` (the structural equality
    the check uses today) or the refusal, reworded for the beam, with the remedy "build the
    beam and the ramp with the same ReferenceParticle, so one knob is the reference of
    both"; a `:flat` or coordinate-only beam skips it, as a lattice without a declared
    reference skips it today. The check compares records, never coordinates or a program
    position, so a continued ramp passes it: a continuation control is pinned beside the
    rewritten probe.
15. D4-12 DEFERRED to stage 6, which lands run provenance once with the three references
    (design, initial, current) when the current one can differ: stage 4 adds no artifact
    group and no ledger column, the machine snapshot in the artifact keeps the design
    references as saved data, and a `docs/todo.md` row states the design's requirement
    and the deferral. This removes the second of the two stage-7 differences of D4-20.
16. D4-13, D4-15, D4-16, D4-18, D4-19 accepted: MAD-X returns `t.reference` and saves it
    in `t.machine.data[:design_references]`; a saved reference records the knob roots its
    energy expression reads and the reader re-checks them; no explicit-reference analysis
    entry in stage 4 (a `todo.md` row); coordinate-only beams keep today's refusal texts;
    the new tests go in `test/suite/beam_reference.jl`.
17. D4-14 accepted as test support only: `_same_reference(a, b; rtol)` compares resolved
    physics for the tests that spell one reference through different keys, its bound
    derived from the rounding count of the four-key conversions and then measured on the
    round trips in Part B, the derivation in its docstring; no placeholder lands, and no
    stage-4 runtime path calls it. Stage 6 is its first runtime consumer.
18. D4-17 decided: the record moves to `src/beam/reference.jl` (not `src/lattice/`), so the
    include order "reference, Beam, Lattice" reads top to bottom inside one directory and
    `src/lattice/` keeps only records over the line layer. The coordinator edits the two
    `AGENTS.md` source-map bullets in the same step.
19. D4-20 decided: stage 7 compares the existing-driver wrapper's `params` string as
    physics (the derived view must reproduce today's values exactly) and declares the
    `reference` string's change for flat-keyword beams by name, with the reason, in the
    comparator's allowlist; nothing else is declared.
20. Sub-batches: the stage-4 plan's 4A, 4B and 4C may each close with a local commit by the
    coordinator after its named checks; the pair's one lane, the two reviewers, the
    corrections, the final lane and the closing commit follow stage 4's last sub-batch, as
    for stages 1+2.

Amendments after stage 3's implementation (2026-12-02, coordinator):

21. Ruling 3, narrowed: the non-frozen validation and profiling scripts (22 files, 46
    `sigma` calls, listed in the stage-3 record and the `docs/todo.md` row) stay on the
    warned legacy path with the remaining test sites until stage 7 completes the
    migration; each carries recorded outputs, and a move needs its own round-trip check
    of the script's values, so they move together, once, with the stage-7 list.
22. The four-part reorganization of the `Beam` docstring (reference and population,
    distribution, optics and emittance, policy; compatibility apart) lands in stage 4,
    whose reference and population part is the one that changes; stage 3 rewrote the
    optics and emittance part and the compatibility guidance for `sigma`.
23. The preservation instrument's CUDA arm is recorded, not judged, until stage 7 states
    the rule for the families whose device reductions are not deterministic (PIC,
    Gaussian-PIC, Spectral): stage 0 measured each record's run-to-run spread as a
    "control floor, not an acceptance tolerance", and the comparator compares bits.
    Stage 3's CUDA arm against the stage-0 archive read "different" for three reasons,
    told apart in its record: the archive's compiled projections and `append` receipt
    predate the stage-0 corrections (the same two differences appear on CPU between the
    archive and the unchanged ae2c764 tree, whose coordinates are exact), and the final
    states of the 24 non-deterministic records differ at or under their own floors while
    the 16 deterministic records are exact throughout. Stage 7 regenerates the old-tree
    arms with the final instrument, which removes the first two by construction, and
    rules on the third before the final comparison, in writing, as a tolerance or as a
    physics-level comparison.
24. The 4B-0 run-time census (62 testsets, one process) found no flat input or `npart`
    that rounds differently through `Float64`, no complete flat triple the reference
    record refuses, and three partial flat sets: the static defaults probe and two
    dynamic ones in one `legacy.jl` testset that probe the strong-strong preflight's
    zero-factor refusal. Disposition: all three become construction-time refusals of a
    partial flat set, each asserting both remedies by name; the preflight's zero-factor
    refusal keeps its probe on a coordinate-only beam, so that check stays executed;
    nothing is exempted. Stage 4B continues in a fresh worker session from the plan's
    step 4B-1, the first session's context being spent.
25. Three refinements from 4B's implementation, accepted: a copy of a beam that carries
    physics (the contract twins, the shard copy) goes through the internal backend copy
    `_beam_with_rep`, which keeps the original's reference, population and spelling flags,
    while the public adopting constructor `Beam(rep, backend; reference, npart)` records what
    it is given as `:reference`; that constructor refuses a `MultiProcessExecutionPolicy` by
    name with the remedy `Beam(n_global, policy, T; ...)`, since an adopted representation is
    a beam one process holds whole; and the preflight's zero `mc2`/`r0` branch on the kicked
    beam, unreachable once every constructible beam has a complete reference or none, stays
    as a defensive branch (no guard removed), the source beam's zero-charge check being the
    one that still executes.
26. Ruling 14 corrected at 4C-5, on the worker's finding. The ramp's run check guards the
    LINE against the ramp: the lattice's declared reference is the knob the line's cavities
    are expressed over, and the check refused a ramp driving another knob ("one knob is the
    reference of both"). A beam cannot be that check's subject: it stores a resolved numeric
    copy of the reference it was built on (`_numeric_reference`), while the ramp's is
    knob-built, so the structural equality ruling 14 named is false for every beam on a ramp,
    the ramp instrument's included; and comparing against the knob's current value would be a
    program position, which the design forbids. The guard's subject therefore moves with the
    reference's new home, not to the beam: for every design reference the task's machine
    saved under `data[:design_references]`, `saved == ramp.reference` (the structural equality
    the check uses today, numeric against knob-built unequal as today) or the refusal with
    the remedy "build the ramp with reference = the design reference saved for lattice NAME,
    so one knob is the reference of both"; a machine with no saved design reference skips the
    check, as a lattice without a declared reference skipped it; the beam is never compared,
    so a continued window passes (the control stays pinned); the existing probe (another knob
    under the same species) is rewritten to the saved-data form. A stronger guard, that every
    ring cavity's `beta0` and `strength` expressions depend on the ramp's knob, is the
    coupling the check approximates; it is a `docs/todo.md` row for stage 6, which reworks
    the ramp's normalization, not a stage-4 change of acceptance.
27. Amendment 26 refined at the pair's correction batch, on the worker's finding: the
    pre-4C check walked the TASK's lattices and compared each one's own reference, so its
    translation compares the design reference saved FOR THE LATTICE THE TASK TRACKS (the
    entry of `data[:design_references]` keyed by the task machine's lattice name; a bare
    `ReferenceParticle` saved under that key applies to every lattice), not every entry the
    machine saved: a two-lattice machine saving one reference per lattice (the EIC example,
    electron and proton) must not refuse a proton ramp on the electron ring's entry. The
    S4-1 warning fires when the task has a lattice and no entry for it (none saved at all, or
    the saved table has no entry under its name); the data-preserving remedy
    `Machine(m[:NAME]; data = m.data)` therefore holds for every machine; a continued window
    still passes; the two-reference case is pinned.

### Coordinator rulings at stages 5 and 6 (2026-12-02), on the plans

Written by the coordinator after the stage-5 and stage-6 plans (Part A, read-only;
`result/api_migration_2026_12_01/stage5_plan.md` and `stage6_plan.md`) and before the
"go" for stage 5. The plans' decision numbers are kept; the rulings continue the
numbering of the earlier sections. Each binds the pair's implementation and its two
reviewers; a condition is part of the stage's acceptance.

**Stage 5.**

28. D5-1 accepted: `Lattice` becomes a mutable struct whose structural fields (`line`, knob
    roots, `eltype`) are `const` and whose `beam::Union{Nothing,Beam}` slot is the one
    replaceable field; `===` thereby means object identity (D5-19 recorded as its one
    observable consequence: two `Lattice(L)` objects of one name record no machine). The
    slot is excluded from equality, hash and snapshots; reading leaves it `nothing`; a derived
    lattice starts with `nothing` (D5-15: no `beam` keyword on `with_overrides`); `show` is
    unchanged (D5-12); attaching checks the type only, execution validates the actual beams
    (D5-16).
29. D5-2 accepted: `execute!(task::StrongStrongTask, beam1)` means `(beam1, nothing)` and
    never duplicates the first beam; both execution tables are pinned verbatim.
30. D5-3 accepted as a public option with every obligation of one: the `machine` keyword on
    both task constructors carries provenance and never selects; each slot's lattice must be
    one of the machine's by identity, a tuple slot cannot take one, both refused by name
    before any state changes; `ConfigurationOptionMeta` in both schemas; the
    `:run_artifact_output` receipt gains the machine's name; the inactive case (no artifact,
    no ramp) pinned coordinate-identical; `validate_configuration_metadata()` and the
    effectiveness contract pass; the registry snapshot regenerated. The ramp's run check reads
    the tracked lattice's name from the task's slot (amendment 27's rule kept) and its remedy
    becomes `TrackingTask(machine[:NAME]; machine = machine)`; the ruling-27 remedy text in
    the earlier sections is superseded by this one from stage 5 on. Stage 7 declares the one
    receipt field by name, as ruling 19 declared the `reference` string.
31. D5-4 accepted: the three listed Machine-taking spellings and the unlisted fourth
    (`StrongStrongTask(m1::Machine, m2::Machine)`) are retired by deprecate-and-keep through
    the campaign's one table, warning once and forwarding exactly to the explicit form with
    `machine = m`; stage 7 removes the methods. Every repository caller moves first; the
    once-per-process warning is checked against the suite's strict log captures with the
    stage-4 capture scans before the lane.
32. D5-5, D5-6, D5-7, D5-10, D5-20 accepted: one process-wide admission table behind one
    lock, keyed by `Base.dataids` of each coordinate array's root (two disjoint views of one
    buffer share storage and are refused; an equal copy does not), serving the pair refusal
    and the admission of every route, the coordinate-only `rep` route included; released in
    the same `finally` as the per-task guard; a refused admission releases nothing of the
    holder; `lattice.beam = x` refused while a call that resolved it runs; `StrongStrongTask`
    gains the per-task guard it lacks; under a multi-process policy the refusals are local and
    precede the policy's activation, the assumption (every rank builds the same beams and
    attachments) written in the docstring and the record. Whether a device array reports its
    buffer through `dataids` is measured before anything rests on it. The table's emptiness
    after refused, failed and successful calls is pinned, once late in the suite as well.
33. D5-8 conditioned: Part B measures today's behaviour of one observer object placed in
    both lines of a same-lattice strong-strong task; if a shared object would record both
    beams in one place (a memory-mode BPM, a shared occurrence counter), the strong-strong
    compile refuses it by cause, the F-89 class, and the record states the measurement; if
    the runtime already keeps per-beam owners for every observer kind, no refusal lands and
    the record says so. D5-9 accepted: the record-keyed recompile on a swap stays, with the
    two pins (identical spectral tables at an unchanged seed; no recompile on an
    aperture-free line).
34. D5-11, D5-13, D5-14, D5-17, D5-18 accepted: the new suite file
    `test/suite/task_selection.jl`; both machine examples on the explicit forms with
    `machine = ...` and the strong-strong example attaching its beams, printed numbers
    unchanged; the preservation instrument's `route =` argument (default `explicit`) and the
    parity driver's `attached` route, each keeping one spelling that builds on 7e0b74a; no
    new receipt for the resolution (the artifact's existing initialization receipts identify
    the beam, pinned identical between the attached and the explicit route of one beam); no
    `configuration_report(task)` without beams. (Superseded by owner decision 9b, 2026-12-05:
    `configuration_report(task)` resolves the default beams through the helper `execute!` uses,
    record `../history/api_cleanup_2026_12_05.md`.)
35. Stage 5 lands what stage 6 needs (D6-13): the executor receives the resolved Beam at
    one place, the new-beam validations (including stage 6's entrance check, ruling 40) run
    before `next_turn`, coordinates, references, loss owners, artifacts or receipts move, and
    a replaced default keeps the task's absolute turn; if resolution sits inside the window
    executor, the stage-6 scope moves with it.

**Stage 6.**

36. D6-1, D6-2, D6-15 accepted with the parity obligation first: both RF cavity kinds store
    their physical inputs (voltage, e0, mc2, charge; frequency or harmon) and derive the
    normalized triple at compile by today's arithmetic in today's order and types, so
    `ThinRFCavity(spec)` is bitwise identical to the strength-built element (plan item 8.1
    runs first and, if the numeric and expression-tree paths differ by an operator, the
    prepared arithmetic follows the tree's); the dependence is a fourth field of the
    `TurnModulated` wrapper (`isbits`), never a member of a noise container, so RNG ids,
    slots and absolute turns are untouched; no format bump (element parameters are
    schema-driven), and a strength-built spec keeps its fixed-input semantics.
37. D6-3, D6-8 accepted: the compatibility route first. A ramp whose only reference
    consumers are prepared cavities takes the `:prepared` route (no recompile; the knob still
    assigned per step with the ramp's own epoch moves attributed, so the stale check does not
    fire and a user hook moving the knob is still seen); anything else keeps today's
    whole-line `:recompile` route; the route is chosen once per compile and named in the
    `:reference_ramp` receipt; old/new flat-turn parity, split and continued windows and the
    final-window boundary step are pinned before any new physics lands.
38. D6-5, D6-7 accepted: `Beam.reference` is the CURRENT reference, moved only by the
    executor's transition at a completed window boundary and after a single accelerating
    pass (the exit reference, every observer and downstream consumer seeing the matching
    boundary); a `const construction_reference` beside it is provenance, the frozen energy
    that `_beam_scalars` and every scale consumer keep reading in the API-only route (the
    owner's unchanged-results requirement; D6-10: no live-energy switch lands, the measured
    correction and explicit migration stay a todo row), and the difference is visible
    (`E0_current` in the strong-beam factors receipt). The bare assignment stays refused; the
    transition is the executor's alone.
39. D6-6 accepted: a `ReferenceRamp` beside a `ThinAcceleratingCavitySpec` is refused at
    placement (the design energy would be rescaled twice); strong-strong ramping stays
    refused; repeated accelerating passes in strong-strong are refused with their todo row.
40. D6-4 accepted as the docstring's own intent made executable, under ruling 17: the
    entrance check compares the beam's CURRENT reference with the program's record for the
    first turn of the window through `_same_reference` with its derived bound (now a
    runtime consumer, moved to `src/beam/reference.jl` with the test helper forwarding,
    D6-14), refusing by name a beam normalized to another energy than the program names
    for that turn; a continued window passes because the field is current; the accepted
    cases (first window, continued window, a new beam at the matching energy) are pinned
    beside the refusal, and stage 4's caution is satisfied because no coordinate is read.
41. D6-9 accepted (ruling 15 discharged): the `/beam_references` group holds one row per
    `execute!` and beam (slot, beam, source in {beam, ramp, accelerating, none}, completed,
    the design, initial, current and construction references as charge, mc2, key, value),
    written so a crash never leaves a torn row; its receipt appears only when a reference
    can move, so fixed-reference records are unchanged; `read(out, :beam_references)`;
    `docs/design/run_artifact.md` beside the ledger; the comparator's `NON_PHYSICS_OUTPUTS`
    gains it with the reason.
42. D6-11, D6-12, D6-16 accepted: recorder nominals stay window-start on a ramped line
    (documented, a todo row for a per-turn nominal series); the new suite file
    `test/suite/reference_preparation.jl`; the physical-input form takes its reference from
    the executing Beam or `compile_runtime(spec; reference)`, refused by name without either,
    no silent precedence between a literal reference and the context.
43. Stage 7 inherits the differences the stage-6 plan declares (the `two_noise` ramp case
    running instead of refusing, `beam_reference_E0` current on later windows of a changing
    program, `recorded_reference_E0` the exit energy after a pass, the repeated strong-strong
    case refused, the receipts `:beam_references` and `:reference_ramp.route`, the group as
    non-physics) and declares each by name with its reason in the comparator, as ruling 19
    did; every other field is compared.
44. Order and cadence: stage 5 is implemented and committed first (its sub-batches may each
    close with a local commit); stage 6 starts from stage 5's close on `octopus-api-late`;
    then the pair's one lane, the two reviewers (report skeletons indexed before the lane),
    the corrections, the final lane and the closing commit, as for the earlier pairs.
45. Ruling 36 refined at the pair's correction batch (stage-6 review lead R6-2): a stored
    physical input of a voltage-built cavity keeps the precision it was given, bit for bit,
    through construction and the snapshot (the typed form stores the registry example's
    Float64 inputs as given, so "store in T" would break the bitwise identity ruling 36
    requires), and the snapshot writes a scalar float in the codec's typed-value form
    whenever the reader's rule would otherwise retype it: a given-precision RF input
    narrower than Float64, or any other key's float narrower than the element's numeric type
    or the lattice's eltype. The rule is general and additive (no format bump); the reader
    decodes the form on every key and refuses by name a type outside Float32 and Float16 or
    a non-number. The one-precision-rule pin covers these keys with the rule they obey, and
    a Float32 element compiles bitwise after a round trip in both spellings. Recorded beside
    it: a residual 16 bytes per turn on the prepared ramp route (one boxed value, 1.1 % of
    the toy ring's bytes, within the suite's cost pins) and the pre-existing refusal of an
    all-Float32 accelerating cavity at gamma 2.66 by a one-eps residual of
    `_check_reference_pair`, both `docs/todo.md` rows, not blockers.

### Coordinator rulings at stage 7 (2026-12-03), on the plan

Taken on the stage-7 plan (`result/api_migration_2026_12_01/stage7_plan.md`, decisions D7-1 to D7-16)
before its first edit; the plan's other decisions are accepted as written.

46. D7-1 decided (b): the four Machine-taking spellings are removed with one refusal by name where a
    `Machine` reaches a line position (`_element_tuple(::Machine)`, naming both replacements and the stage
    that removed the forms) and two stubs for the two `StrongStrongTask` arities nothing else catches; one
    testset replaces the compatibility testset (the four spellings refused with the replacement in the text,
    nothing built, no warning); the four `_DEPRECATIONS` entries and the tripwire's four probes go, the table
    keeping its seven entries (D7-14: the strong beam's four, `Beam_sigma`, `LumpedRadSpec_sigma`,
    `Beam_params`, none of which the design text retires in stage 7). Every caller is found first by the
    three instruments of D7-11, before and after the edits.
47. D7-2 decided (i): a `sigma` site whose round trip `sqrt(T(beta) * T(emit)) === T(sigma)` misses in any
    plane keeps `sigma` with a one-line comment carrying the ulp deviation and is listed by `file:line` in
    the record and the closed todo row; a site the table cannot value is kept and listed as unvalued, never
    guessed; every bitwise site moves to the expression form `emit = sigma .^ 2 ./ beta`. The BOTH site
    (`validation/beam_optics_interface_consistency.jl`) passes one size keyword per arm and keeps its
    `sigma` arm as the script's subject, listed as such. The frozen stage-0 instruments, the production
    fixtures, `emittance_interface.jl`'s pins and `beam_reference.jl`'s refusal probe keep `sigma`.
48. D7-3 decided, the rule ruling 23 asked for, stated before the CUDA arm runs: a record whose control
    floor is zero on the archive, the regenerated old arm and the new arm is judged bitwise as on CPU; a
    non-deterministic record (PIC, Gaussian-PIC, Spectral) has its initial state, turns, losses and compiled
    projection exact and its final coordinates accepted when the maximum absolute difference is at most
    `2 F_r`, `F_r` the largest of the three control floors of that record, its artifact observables judged
    by the same rule on floors measured for them (the instrument records each repeat control's outputs
    beside its digests, a 7A-0 edit run on both trees); `F_r` and the ratio are printed per record. The
    factor is 2 (two trees' draws on opposite sides of one tree's seven-repeat spread; a larger factor
    admits what the device resolves). A record above its bound blocks the stage until diagnosed by the
    physics-level comparison (ensemble means and spreads of luminosity and moments at the other tree's
    control count); a deterministic record that shows a floor on a regenerated arm moves the partition,
    and the record says so by name. The CPU arm remains the exact arm for every physics claim.
49. D7-4 decided, the full roster: preservation CPU four threads both precisions, explicit on both trees and
    attached on the new; preservation CUDA explicit on both trees (the attached CUDA arm skipped: the
    attachment is host bookkeeping, shown identical on CPU); the two MPI arms of stage 0 on both trees at
    stage 0's `repeats=3` plus the two-rank attached route on the new tree (the one divided run of stage 5's
    default route, the admission receipts compared); the ramp instrument CPU one thread and CUDA, the
    acceleration witness, the parity driver ws and ss on CPU, each on both trees; the parity driver on CUDA
    on the new tree; the fused-tuple probe of ruling 53. `baseline_cpu1` and `baseline_cpu1pool1` are not
    regenerated (their purpose, the worker policy shown consumed, is the counterfactual control inside every
    arm since the stage-0 corrections; stage 7 touches no concurrency surface) and the micro-fixture timing
    arms are not run (owner item 2). The MPI alternative that saves 23 minutes is declined: the pair record
    lists MPI as unverified for stages 5 and 6.
50. D7-5 and D7-16 decided: `api_migration_compare.py` gains a declarations file (`--declare`), each entry a
    prediction with its kind, the records it is expected in, the expected old and new shapes or values, its
    reason and its ruling; every difference row is attributed to exactly one declaration or fails as today;
    an unmet declaration fails by default (`--report-unmet-declarations` downgrades it to a report for a
    deliberate partial roster), and the output lists the records each declaration matched. The TOML-directory
    comparator kept as evidence in the 3+4 directory is promoted to `validation/api_migration_compare_toml.py`
    with the same declarations and its own self-controls (an injected difference, a missing file, a declared
    but absent entry), so every stage-7 comparison rests on an instrument. The declarations file holds the
    thirteen rows of the 5+6 pair record's table, ruling 30's `machine` field and ruling 19's `reference`
    string for flat-keyword beams, with expected values (the program's energy for a later window, the chain's
    exit energy, the refused case's `accepted = false`), never "may differ"; the `params` string is compared
    as physics; nothing else is declared.
51. D7-7 refined, the owner's one interleaved run: the fixtures judged by the 10 % rule are the two frozen
    production drivers' points (`benchmark_track_cpu.jl` bare and with the artifact,
    `benchmark_collide_cpu.jl` for `pic`, `gaussian_pic`, `spectral`, `gaussian`, at stage 0's sizes) and the
    parity driver's ws and ss points (the machine-description routes stages 2 and 5 rewrote); the unchanged
    ramp validator is a fourth fixture REPORTED with its expected shift, the prepared route's speedup of
    ruling 37, and does not block. Order old, new, new, old per fixture, consecutive, through the final
    wrapper on both trees; every process under the same binding, `numactl --cpunodebind=0 --membind=0` (the
    form the 2026-11-28 measurement used; the OS places threads on distinct cores inside the node, which
    `--physcpubind` of five logical CPUs cannot promise), with `numactl --show`, `lscpu` topology, the load
    average and the NFS `mountstats` lines recorded at each launch; the host carries nothing else. Judgement
    per fixture on the per-repeat times the wrapper retains: a median shift above 10 % blocks until diagnosed
    (per-element decomposition first); between the fixture's own interleaved spread and 10 % reported beside
    the numbers; at or under the spread, noise. The coordinate fingerprints of the four arms are exact or the
    run is a physics finding regardless of timing.
52. D7-8 decided: R2-1 fixed now (the wrapper derives the recorded symbols from the included driver's `const`
    declarations plus the one hand-list of result bindings, and records every `OCTOPUS_*` switch the driver
    text reads with its resolved value or its default, a red control showing a dropped `const` fails); R1-4
    fixed now (`environment_rank*` among the stems a used `out=` refuses, the two-run probe red first); R4-4
    disposed: the stage-0 summary files stay as the records they are, the comparators' outputs and the arms'
    receipt lines are the summaries from stage 7 on, and the row closes as "retired for the comparator's
    outputs" with the statement in the stage-7 record.
53. D7-9 decided: one standalone CUDA probe rebuilds the 1024-operation Float32 and Float64 fixtures as the
    stage-0 instrument did and records the refusal's text and payload sizes against the stage-0 numbers
    (stage 6's fourth `TurnModulated` field is the neighbour question); reported, not judged; the row carries
    the measurement as a pre-existing limitation for the owner.
54. D7-10 decided: the old tree is a `git archive` export of `7e0b74a` under
    `/tmp/claude-320114/api_migration/old_7e0b74a` (no worktree registration), its four frozen drivers
    verified against `starting_manifest.json` before any run, the final instruments copied over its own; the
    old MPI arms use a copy of the stage-0 resolved environment with the one `path` line rewritten to the
    archive, every arm printing `pathof(Octopus)` from inside (the MPI arms from a rank) into the evidence.
    Precompiles run serially with nothing else live.
55. D7-12 decided: 7A closes with a local commit by the coordinator after its named checks (the instruments
    of 7A-0, the removals, the `sigma` moves, the re-walk, the documentation, the extracted sweeps and the
    `only=` runs green, the snapshot diff empty); 7B and 7C close with one commit; 7D's closing commit follows
    the reviewer's correction cycle and the fresh lane, with the rerun rule of the plan's section 4 for any
    correction that touches runtime or an instrument. No commit carries a placeholder. The design note's
    "superseded" markers and this section are the coordinator's and ride 7A's commit.
56. D7-13 decided, the todo row's wording for `emittance_interface.jl`: 23 sites (the census's SIGMA and
    BOTH rows: the stage-3 review's 20 `Beam` and `LumpedRadSpec` heads and 3 raw
    `ElementSpec{:lumped_radiation}` heads; 5 of them refusal probes passing `sigma` beside `emit`), the
    deprecated route's own pins, which stay.
57. The moved scripts and the MPI blocks: the two lane-gated MPI blocks ("The multi-process seam runs under an
    MPI launcher", "The developer harnesses run divided under an MPI launcher") run extracted under the
    launcher in 7A-2, not deferred to the gate; every moved script is parsed, and run at its smallest
    configuration where its header gives a CPU-only one on this host, the CUDA-capable ones left to the
    gate's CUDA arm and the long studies listed as not run, the list in the record; the round-trip table is
    the moves' evidence, the runs their parse and behaviour check.
58. Ruling 48 amended at row 5 of the comparison matrix (2026-12-04): the within-process floor (the
    seven repeat controls of one process) under-covers the device's between-process spread of the
    Float32-quantized artifact moments. The one-spelling control, the `7e0b74a` tree run in the
    stage-0 process against the same tree regenerated in 7B, exceeded the `2 F_r` output bound on 10
    of the 24 non-deterministic records (ratios up to 4.66), while OLD against NEW exceeded it on 3
    (one moment leaf each, ratios 2.11 to 2.75); every final coordinate stayed within `F_r` in both
    comparisons and the 16 deterministic records bitwise. The bound stays as the trigger and nothing
    is relaxed. The diagnosis ruling 48 requires is the between-process experiment: each refused
    case run in three separate processes per tree at the arm's settings (`repeats=7`), and a refused
    leaf is device noise when its OLD and NEW ensembles (every run and whole-window control of every
    process, the stage-0 archive's run joining the OLD ensemble) overlap or sit apart by no more than
    the larger tree's own between-process range, the case's luminosity series agreeing within their
    spreads; a leaf whose ensembles separate beyond that is a physics finding and blocks. The matrix
    row keeps the floor rule's verdict beside the diagnosis, with the per-leaf ensembles in the
    evidence.
