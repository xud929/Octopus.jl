# Element constructors, beam references and task interfaces

**Decision date: 2026-11-30. Status: agreed direction, implementation pending.**
The owner requested this design note first, with implementation in a later
campaign. The [implementation row](../todo.md) remains open until the stages
below land with their evidence. The [design review](../history/audit_api_reference_and_task_design_2026_11_30.md)
records the source investigation and the checks of this documentation batch.
Examples of new interfaces below are proposed interfaces, not current APIs.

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
and change only the input spelling in its new-tree counterpart.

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
reference ownership; it does not claim they have already been removed.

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
