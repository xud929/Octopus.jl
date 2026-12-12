# Current Runtime Notes

This document describes the current implementation details. These details are
allowed to evolve and should not be treated as permanent architecture.

## Current Particle Representation

The current executable examples use `Phase6DRep`, a structure-of-arrays
representation for six-dimensional coordinates:

```text
(x, px, y, py, z, pz)
```

Other representations may be added later.

Beam initialization supports Gaussian coordinates (the count-taking default),
bounded uniform random coordinates, and endpoint-inclusive Cartesian grids
(the no-count constructor). The new bounded modes construct Float32/Float64
coordinates on the host and upload once for CUDA; they do not apply Gaussian
standardization or optics maps. MPI uses the existing whole-beam construction
and contiguous-shard strategy. The initialization receipt reports the global
macroparticle count and resolved grid shape; physical `npart` remains global.
Since plan step 5b the schema also enumerates the Gaussian class (`beta`,
`alpha`, `emit`, `cutoff`) and the RNG class (`rng_id`, `rng`), and the receipt
records each as the draw read it: the resolved Twiss tuples and emittances in
the coordinate type, the cutoff, the counter stream drawn beside the requested
id (`nothing` when an explicit `rng` drew) and the explicit generator's type; a
class inactive on a bounded form is `nothing` there.
See `?Beam`, `?beam_initialization_option_schema`, and
[`design/beam_initialization.md`](design/beam_initialization.md).

## Current Tracking Interface

`TrackingTask` admits one execution or explicit state-clear operation at a
time, guarded atomically before compilation. Distinct tasks can execute
independently. Tune/reset bindings and loss records identify mutable coordinate
arrays weakly; immutable array views and their parents are retained until that
owner is cleared or replaced, so garbage collection cannot invalidate a live
view's particle identity.

`PhaseSpaceResetSpec` compiles to a task-only sentinel, classified as
`NonSymplectic6DMap`. `TrackingTask` gives it an isolated capture/restore
segment and keeps its snapshot outside compiled-line and plan caches. The six
coordinate copies reside on the beam's existing backend; MPI stores one local
snapshot per rank. A reset task retains bounded per-window loss totals and
the last trial, while optional artifact products `reset_trials` and
`reset_losses` store per-trial history. Retaining earlier execution windows
requires `RunArtifact(path; append=true)`; replay replaces rows from its
starting turn onward. Ordinary tracking keeps its cumulative
loss record unchanged. See [the design](design/phase_space_reset.md) and
`?PhaseSpaceResetSpec` for lifecycle and placement restrictions.

The current `Symplectic6DMap` tracking primitive is:

```julia
track_particle(Symplectic6DMap, elem, x, px, y, py, z, pz)
```

It receives one particle as `(x, px, y, py, z, pz)` and returns the updated
six-tuple. Runtime elements are callable and delegate to this primitive today.
`src/track/` owns the current fusion helpers. Concrete element-specific
implementations live with their element definitions under `src/elements/`.
Future tracking methods may introduce different primitives.

## Current Element Sequence Representation

Element sequences are currently represented as tuples and passed through
`fusedTrack`. `fusedTrack` recursively expands nested tuples of callable
runtime elements.

`TrackingTask` normalizes compiled runtime output to a flat tuple before
execution, so future `compile_runtime` methods may return either one runtime
object or a tuple of runtime objects.

`TrackingContext` is currently an immutable, `isbits` execution context with
`turn::Int64`, `seed::UInt64`, `rng_method::UInt8` and `index_offset::Int64`
(the global particle-index offset of a shard, multi-process step 3a, so the
counter RNG keys on the GLOBAL index; `0` in every single-process run). It
snapshots the Octopus global RNG state when constructed. Use
`with_turn(ctx, turn)` to create a copy with a different turn value and
`with_index_offset(ctx, offset)` for the shard offset; this keeps the
construction of a modified context in those helpers. The old coordinate-only
fused tracking API is still
supported:

```julia
fusedTrack(elems, x, px, y, py, z, pz)
```

The context-aware overload is:

```julia
fusedTrack(ctx, elems, particle_id, x, px, y, py, z, pz)
```

Runtime tracking objects may overload:

```julia
elem(ctx, particle_id, x, px, y, py, z, pz)
```

Deterministic runtime objects fall back to their existing coordinate-only
callable method. `LumpedRad` uses this context-aware path for stochastic
excitation with `ctx.seed`, `ctx.turn`, its element `rng_id`, and
`particle_id`, allowing task-driven CPU and CUDA tracking to share one
counter-RNG interface.
Its tracking method is a strict component mask: `Radiation6DMap()` permits
damping and excitation, `Damping6DMap()` permits damping only, and
`Diffusion6DMap()` permits excitation only. Within that mask, `is_damping` and
`is_excitation` remain explicit enable switches; an omitted `is_excitation`
follows the emittance. Damping turns must be positive (`Inf` is allowed for an
exact no-damping limit), optics must be finite with positive beta, and the
excitation's equilibrium is `emit`, the geometric rms emittances of the
decoupled modes (API migration stage 3), stored on the spec and turned into
the excitation amplitudes at compile with the placement's beta
(`sigma = sqrt(beta * emit)`); each entry finite and nonnegative, absent
meaning damping only. The keyword `sigma` was removed in the API cleanup
(owner decision 6, 2026-12-05) and is refused by name; a spec an older tree or
snapshot stored with `sigma` keeps its rule (nonnegative in all planes to
enable excitation, negative in all planes to disable it) and is refused beside
`emit`, as an explicit `is_excitation = true` without either is. Invalid combinations are rejected during runtime
compilation rather than silently disabling radiation.
The excitation variance uses `-expm1(-2/damping_turns)` so long damping times
remain representable in `Float32` even when the stored damping multiplier
rounds to one.

Line-level observers/actions are compiled into the task runtime line. Active
plans are cached by scheduled hook activity, so inactive hooks do not break
fusion and large lines do not need to be fully replanned every turn. Cached
plans store references to runtime elements; the per-turn hook
`update(elem, ctx)` is pure, and each plan segment holds its element in a
`Ref` that the loop rebinds (the "Turn-dependent elements" paragraph under
"Current Backends" below), so no runtime object is mutated in place.

This is an implementation strategy, not a permanent user-facing lattice model.

## Current Spec Representation

Public element constructors currently return `ElementSpec{kind}` values with a
`Dict{Symbol,Any}` parameter store. This keeps the spec layer flexible enough to
carry descriptive fields such as aperture, alignment, errors, and metadata.

Runtime element objects remain compact typed structs compiled from specs through
`compile_runtime`.

Element metadata is currently registered through declarative `ElementMeta`
records, normally via `@element_spec begin ... end`. The public query functions
such as `parameter_schema`, `example_spec`, `construction_help`, and
`element_help` read from that metadata registry.

## Crossing-Angle Coordinate Maps

`LorentzBoostSpec` and `RevLorentzBoostSpec` compile with
`NonSymplectic6DMap()`, not `Symplectic6DMap()`. Hirata's forward and reverse
crossing-angle transformations are an exact inverse pair, but in the tracked
accelerator coordinates their Jacobian determinants are respectively
`sec(angle)^3` and `cos(angle)^3`. They are therefore tagged
`:quasi_symplectic` and validated by their determinant and inverse relation,
rather than by the standalone canonical-symplectic criterion. See
`docs/theory/beam_beam_longitudinal_kick.md` for the collision model and
`validation/symplecticity_validation.jl` for the executable check.

`Linear6DSpec(matrix=M)` is reserved for canonical-symplectic maps. Both the
public spec constructor and the compact `Linear6D` runtime constructor verify
`transpose(M) * J * M = J` in `(x, px, y, py, z, pz)` order. The tolerance is
derived from the numeric precision and the componentwise magnitude of the
products in each residual row; it is not a fixed physical threshold.

## Current Backends

The current backend tags are:

- `CPUThreadsBackend`
- `CUDABackend`

Current task execution infers a default execution policy from beam or
phase-space storage. A supplied policy selects execution for that storage; it
does not migrate arrays. Storage/backend and CUDA-device mismatches are rejected
before tracking mutates the beam.

CPU tracking uses a bounded fusion plan for large lines. An ordered host
plan dispatches concrete element batches while retaining particle contexts,
logical workers, intermediate numeric precision, stochastic streams and
physical assembly entrance/exit maps. Small lines keep the fused route.
Host linearization uses the same ordered operations through a private
callable. The internal fusion bound is an execution detail, with no new
public policy option; see
[`large_lattice_execution.md`](design/large_lattice_execution.md) for the
decision and verification scope.

Precision: ONE rule for every element kind (owner decision 2026-10-16; fix H
of the crab-cavity noise neighbour audit). Every runtime compiles in
`numeric_type(spec)`: the untyped friendly constructor stores its inputs as
given and that is the promotion of the stored parameters over a `Float64`
floor, so integers and `Float32` inputs give a `Float64` element, a dual or
complex input widens it, and nothing is narrowed; every kind has a typed form
`Spec{T}(; ...)` (also `Spec(; numeric_type=T, ...)` by keyword, the route
reflection uses) that stores `numeric_type = T` and its floating-point inputs
as `T`, so `Spec{Float32}` is the `Float32` element of every kind (the crab
cavity's is `ThinCrabCavitySpec{N,T}`; `:line` has none, its members carry the
type). The placement and design-roll wraps are built in the type of what they
enclose, a misaligned line in its members' common type. A beam whose element
type differs from an element's is refused BY NAME when a task compiles the
line, on both backends and in either direction, with the remedy naming the
kind's typed form (`_required_beam_eltype`, `src/track/Track.jl`, derived from
the runtime's numeric type parameter; the check in `_runtime_entries` and its
strong-strong twin): a `Float32` beam needs `Float32` elements everywhere, the
marker included (fix I, 2026-10-17: its `Marker{M,T}` runtime carries the type
as a bare parameter, so an untyped marker in a `Float32` beam is refused like
every kind and the placement frames built around `MarkerSpec{Float32}` are
`Float32`; before, the marker answered no type and its frames stayed `Float64`
inside a `Float32` line). Measured 2026-10-16 over all 31 registered kinds,
and re-derived by the suite's "One precision rule" testset on every run (both
backends when CUDA is active): with the `Float64` registry example on a
`Float32` beam, every kind refuses by name on the CPU and on CUDA (30 of 31 at
the time, the marker joining with fix I); with the kind's `Float32` typed form
on a `Float32` beam, 31 of 31 run on both backends with `Float32` coordinates;
no `InvalidIRError` anywhere (the two strong beams needed the
literals of their kick and virtual drifts written in the kick's working type,
`oftype(S, 0.5)` and `T(0.5)` -- the same Float64 operations wherever anything
is Float64, Float32 only when everything is -- to compile in `Float32`; the
strong-strong solvers pass their working type to the drift explicitly). A
strong-strong collision runs in ONE numeric type, the beams' (the owner's rule
of 2026-12-07, plan step 7): a solver's type is defined when it is constructed,
so an explicitly typed solver (`PICPoissonSolver{Float32}(; ...)` and its
siblings) colliding beams of another type is refused by name before anything
moves (`_resolve_solver_type`, on the task's preflight, `configuration_report`
and every public `collide!` method), as an element whose type differs from its
beam's is; the untyped form (`PICPoissonSolver(; ...)`) takes the beams' type at
compile, every value given converted to it (a value that would become `Inf` or
zero there is refused by name), and the receipts and reports say which type ran
and whether it was chosen or derived (`numeric_type`). A pair of beams of two
numeric types (a Float32 beam colliding a Float64 one) is refused by name on the
same routes, whatever the solver (`_refuse_mixed_beam_pair`, the owner's answer
2 of 2026-12-08, plan step 8; until then it ran in the two types' promotion).
Kicks, moments and the luminosity are all in that type on every solver, route
and backend; an internal field workspace is the solver's own numerics, outside
the rule (the owner's answer 3 of 2026-12-08), and recorded as
`:field_workspace_type` in the solver's `configuration_report` and
`field_workspace_type` in the `:strong_strong_collision` receipt
(`_solver_field_workspace_type`): the CPU spectral solver solves its field in
`Float64` whatever the beams, the CUDA spectral solver in the beams' type or
`Float32` under `field_precision = :single`, the PIC and Gaussian-PIC meshes
in the beams' type on both backends, and the soft Gaussian has none (its field
is analytic in the slice moments). So Float32
beams give a Float32 luminosity (5.0e-7 to 5.1e-6 relative from the same
coordinates widened to Float64, plan step 6) and a scale times overlap beyond
`floatmax(Float32)` is non-finite (`Inf` on the CPU routes, `NaN` on the CUDA
PIC routes, which scale each overlap cell before summing), warned once per task
and collision by name and
recorded; the one-rank slice-aligned PIC and Gaussian-PIC collides are the CPU
collide bit for bit on Float32 beams, luminosity included. Until the rule an
explicit Float64 solver collided Float32 beams (its kick scales converted, plan
step 6's unit JF), PIC and Gaussian-PIC returned a Float64 luminosity, a stated
Float64 `luminosity_scale` kept the CPU overlap of Float32 beams in Float64
(review lead R2-1), and the soft-Gaussian solver promoted Float32 beams to its
Float64 moments. Before the element rule (the same probe on fix D's tree): every kind ran on the CPU with the
coordinates narrowed on store, and on CUDA 19 ran narrowed and 12 failed at
device compile with an `InvalidIRError`, because a kernel branch on a runtime
flag returned a tuple of the beam's type on one side and of the element's on
the other (the thick-magnet family, both strong beams, the accelerating cavity,
the RF cavity, the radiation element, and `:line` through its drift); fix D put
the two modulated cavities and the radiation element behind the refusal, the
owner's decision put every kind.

The optics form of `Linear6DSpec` has an optional particle-tune runtime,
`ParticleLinear6D`, declared beside its ordinary `Linear6D` runtime in element
metadata. `runtime_examples` enumerates representatives of both. The active
form supports Float32 and Float64; the ordinary map retains its wider numeric
support. A task owns persistent bindings keyed by compiled placement, outside
runtime and plan caches. Each binding holds shared entrance/exit normalization
matrices, three local tune arrays and six cached sine/cosine arrays. CPU arrays
stay on host; CUDA arrays stay on device after one-time host source evaluation
and upload. Bound segments use the ordinary backend tracking kernels without
per-turn source evaluation, trigonometry, or host coordinate copies.

The per-particle distribution RNG is keyed by seed, RNG method, stream ID,
preparation epoch, global particle ID and the named source's plane mask/draw
ordinal. The initialization epoch starts at zero and advances only on an
explicit clear of initialized bindings. Counter component high bits separate
the new stream namespace; the draw ordinal is checked before exhaustion.
Receipts expose the resolved `rng_method` symbol. MPI ranks hold their own
stable global-ID interval and validate/commit preparation collectively. The
current task route is `TrackingTask`; unsupported wrappers and strong-strong
lines refuse before tracking. The lifecycle and initial-loss rules are in
[the particle-tune design](design/particle_tunes.md).

Cross-backend rounding: which quantities agree BITWISE between the CPU and
CUDA kernels and which agree to a few ulps is declared per element kind on its
runtime type -- `_cross_backend_rounding(op)` returning a `CrossBackendRounding`
(the rule and the classes are stated in `src/track/Track.jl`, the declarations
sit beside the runtime structs in `src/elements/`) -- and checked by
measurement: every declaration states its measurement point, the number of
`turns` and the `regime` (the instance conditions) its bound was measured at,
at every turn count up to `turns` (the ulps of a coordinate's scale are not
monotone in the turns), on one beam every declaration shares, the first 10000 particles of
`_contract_default_initial_rep` (`_CROSS_BACKEND_POINT_PARTICLES`;
a class is a maximum over the beam, and a rare particle 1 of 10000 measured
2049 ulps of pz's scale through the chromatic strong-beam drift where 400
particles measured 1.5, before plan step 8's rewrite of that drift), at every count of its first particles a reader
judges by default, `_cross_backend_measured_particles()` (400, the element
contract's 1024, the gate's 2000 and 10000, `_cross_backend_reader_particles()`
by reader name, which the scripts resolve so no run line copies a count: ulps
of a coordinate's scale over fewer particles are not bounded by those over
more, 87059 at 400 against 57701 at 10000 on a quadrupole with 0.5 rad faces;
plan step 6, the review's lead S1-5), drawn at one RNG state, the element
contract's default seed and method (`_cross_backend_point_rng()`; a reader at
another state is NOT JUDGED), and in each precision of
`_CROSS_BACKEND_POINT_PRECISIONS`, Float64 and Float32, every element built in
that type, each class holding a bound per precision (`ulp_bound`,
`ulp_bound_float32`), each its own precision's measurement times four (plan
step 7, the owner's answers of 2026-12-07 to plan step 6's questions 9 and 9b;
until then Float32 readings were a recorded diagnostic against the Float64
bounds; measured 2026-12-07 on the RTX 4500 Ada, no coordinate declared bitwise
parts in Float32, and the Float32 bounds are mostly the Float64 ones or smaller
-- the boosts 4 and 8, an elliptic strong beam 64, a near-round one 64 (its own 32, raised to the elliptic class it refines), since
the cancellations that cost Float64 thousands of ulps sit below a Float32 ulp --
with one exception until plan step 8: a bend of angle 1e-9 with pole faces parted by 1.46e6 Float32 ulps
of z's scale, about 17 % of it, at 0.1 and at 0.5 rad, the faces' px disagreement amplified by the body's
1/b0, so the face classes were 8388608 in Float32, a class that claimed no digit; plan step 8's composed face
momentum brought it to 6 and 7). The suite's "Cross-backend rounding classes" testset
tracks every registry example and every row of the regime table
`_cross_backend_regime_instances()` (and `_cross_backend_regime_instances(Float32)`,
the same rows built in Float32) on both backends on that beam for exactly
its class's turns against its declaration, as do
`validation/tracking_backend_consistency.jl` for every instance of its line
and of the table (its header is the other statement of the rule; the per-kind
table it prints is the current measurement) and
`ElementTrackingBackendConsistencyContract`; all three read the class of the
line the task TRACKS (`_tracked_rounding_class`: compiled and survey-bound,
any line form) and judge it by one rule (`_cross_backend_judgement`): at or
below the point -- no more turns than the class's, the point's beam at a
measured count in a measured precision, the point's RNG state, a bound declared
in the beam's precision -- the class is judged, above it the measurement is a loud
diagnostic and never a pass of the class; the element contract's status stays
its `atol`/`rtol` verdict either way, so a caller that stands for the class
reads `metrics[:rounding_class_judged]` (plan step 6, the review's lead S1-1; owner decision
2026-10-24: the bound is claimed at its turns, no per-turn growth model,
because the measured difference grows with the turns by the amplification of
the tracked motion -- a 1 mrad pitched marker's px 95.5, 223.5, 671.5,
1951.5, 6431.5 ulps of scale at 1, 3, 10, 30, 100 turns). An instance outside
the regime its kind's base declaration was measured in gets, from the same
method, the declaration measured for its own regime: pole faces (any magnet,
any dipole component, up to 0.1 rad and up to 0.5 rad), a curved body's
rotation per pass (up to 1.2 rad, then beyond) and per body step (below 1.56
rad, then 1.56 to 3.14), the half crossing angle of a Lorentz boost (up to
0.03 rad, then up to 0.05 rad, SuperKEKB's 41.5 mrad inside), a strong beam
nearly round where the kernel evaluates (its roundness `eta = hypot(a - d,
2b)/(a + d)` of the transported moments up to 0.01 at some collision point on
the point's beam, `_strong_beam_min_eta`; a beam round at the IP but not at the
collision point is one), a strong beam through the chromatic virtual
drift, damping inside dispersion or coupling maps, a pitch up to 1 mrad and
up to 10 mrad, a transverse offset of any misalignment frame (a pitched one's
pivot shift included) up to 0.1 mm, the enclosed element's class, and up to 1 cm,
that class raised to 1024 in both precisions (an octupole at 1 cm measured y 256
ulps of its scale against its own 64, the displaced element rounding at the
displaced scale), beyond 1 cm unmeasured (fix unit FXE, the review's lead R1-8). Every regime that states a range is guarded on the quantity
the kernel itself uses, against a `_ROUNDING_EDGE_*` constant with table rows
at the edge and just beyond it, and beyond the last measured range the class
is UNMEASURED: every reader reports it NOT JUDGED, outside the measured
regime (a pitch beyond 10 mrad, a crossing angle beyond 0.05 rad, faces
beyond 0.5 rad, a bend turning more than 3.14 rad per step, a patch angle
beyond 0.1 rad or offset beyond 1 m, an x-y coupling coefficient beyond 0.5,
a solenoid turning more than 3.14 rad per step, a thin crab cavity of more
than 8 harmonics or a strength beyond 100). The suite derives every regime
and every edge from the source through the parser and fails on one no row
reaches.
Ulps are counted in the representation's own type (Float32 in Float32 ulps),
and a frame that writes coordinates around an element composes with it by the
line rule. The rule, measured 2026-10-17
(fix I of the crab-cavity noise neighbour audit): both backends round the
IEEE operations alike, but the device fuses `a*b + c` into one FMA where the
host rounds twice -- which multiply it fuses is the compiler's choice in the
surrounding kernel, so a product whose rounding must agree is spelled `fma` on
both sides (`_pt2_fused`; since fix batch 3b, 2026-10-22, the straight drift's
radicand `_ps_radicand` too, after the F-167 guard changed the kernel around the
plain form and the device began contracting it), and the straight drift is
bitwise at a power-of-two `L` because the scaling is exact and its radicand is
the source's -- and the device's libm differs
from the host's by one to three ulp on a few percent of transcendental
arguments. So a coordinate is bitwise across backends only when the kind never
writes it or writes it through single or fusion-exact operations: every
coordinate of a marker and of an aperture (a kill is NaN on both sides), the
momenta of a straight drift (its x, y, z are of the ulp class), px and py of a
thin dipole or quadrupole kick and of the kickers, px and py of the
accelerating cavity (one multiply by rho each), every coordinate of a
damping-only radiation element, a coordinate a dispersion map or a matrix row
returns as it came (a zero coefficient, a unit row), and pz through every
magnet, solenoid and patch (never written). Everything else is
of the ulp class with a stated bound in ulps of the coordinate's scale (at
the 10000-particle point and every turn count up to the class's, plan step
6): 8 to 32 for kicks, cavities, dispersion maps, the patch and a round thin
strong beam, 64 for a straight magnet with content, a round Gaussian strong
beam and the design roll, 128 for a curved body turning up to 1.2 rad per
pass and for the accelerating cavity, 512 for damping inside dispersion or
coupling maps, 1024 for the solenoid and for a curved body turning more than
1.2 rad per pass (the beam's px rotates through a small scale at its second
turn), and large where a kernel cancels
O(1) intermediates against each other (a rolled misalignment or a pitch up
to 1 mrad 2048, a pitch up to 10 mrad 32768, a body turning 1.56 to
3.14 rad per step 65536; the Lorentz boosts were 32768 up to 0.03 rad and 65536
up to 0.05 rad, pole faces up to 0.1 rad 262144 and up to 0.5 rad 1048576
(measured worst on a field-free magnet, the review's lead S1-3), and the
chromatic strong-beam drift's `sqrt(1 - q) - 1` 16384, until plan step 8 formed
the boosts' `h`, the faces' momentum and the drift's `phi` from small quantities:
the boosts 4 and 8, the faces their body's bound, the chromatic drift its beam
shape's) or where the two backends ran two algorithms (a strong beam not round
at every point the kernel evaluates: the Bassetti-Erskine kick 4096, an
algorithm class, the host's `erfcx` against the device's N = 32 Weideman form,
whose difference alone the suite measured on the host, and 8192 for a nearly
round beam, where the two Faddeeva functions cancel more: 1204 ulps at eta 5e-4
against 610.5 on the 110 by 12 um beam; since 2026-12-11 both backends evaluate
one Faddeeva function, `faddeeva_w_upper_reim`, the N = 40 Weideman form inside
Johnson's continued fraction, within 7 eps of the exact w in Float64, and the two
kicks agree to the bit on the host); the curved frame's body
and the solenoid were 8192 and 4096 while their path lengths cancelled two
numbers near L, and are 64 and 128 since fix batch 3 unit K formed the excess
from small quantities, 2026-10-17 (1024 for the solenoid since plan step 6
measured it up to 3.14 rad per step). A line is bitwise in a coordinate only when no member writes it or
every member is bitwise. A line of more than one member that is not all bitwise is judged only where a row
of the regime table measures it as a line (keyed with the frames it is tracked in, so a misaligned row's line
does not stand for the bare line or another offset; fix unit FXE, the review's leads R1-7 and R1-8: an exact
lens bringing a rounding lens's px back to its scale measured 512 to 768 ulps against the rounding member's 16) (`line_bound`, its own
measurement times four in each precision; `_measured_lines`), and every other such line is UNMEASURED and
NOT JUDGED (fix unit FXB, the review's lead R1-1): no bound composes over members, since a line can map a
large intermediate scale onto a small output one -- a thin lens of k1l = 100 then a 1 cm drift measured x
512 ulps of its scale against the members' summed 24, and the DBA cell of `validation/lattice_cells.jl`
px 149 against its largest member's 128. The six cells that script judges (`_lattice_cell_specs`, at
`_LATTICE_CELL_WORKING_POINTS`) are such rows. A pin that compares the two backends consults the
class instead of claiming "bit for bit" by observation: the surveyed-cavity
pin did, and held for z alone until the drift changed under it.

Use `CPUThreadsExecutionPolicy(threads=:auto)` for CPU storage. An explicit
integer is an Octopus logical-worker limit within Julia's default thread pool
and must not exceed `Threads.nthreads(:default)`.

Use `MultiProcessExecutionPolicy(threads=:auto, ranks=:auto)` for CPU storage
across MPI ranks. It composes `CPUThreadsExecutionPolicy(threads)` per rank, so
at one rank it is that policy exactly. `ranks=:auto` accepts whatever the
launcher started; an integer must match the communicator exactly. MPI itself is
a weak dependency: without it loaded the process is a communicator of one and
the collective seam runs its serial passthrough. A tracking task is divided by
holding a shard of the beam: `Beam(n, policy, ...)` takes `n` as the WHOLE
beam and hands each rank its own contiguous slice. Under the default
`shard = :chunk_aligned` that slice is a run of whole reduction chunks, so the
rank count must divide the 64 chunks (1, 2, 4, 8, 16, 32, 64) and any other
count is refused by name. `shard = :balanced` (2026-11-23) lifts that
restriction: where the rank count divides 64 it is the aligned rule bit for
bit; elsewhere each rank gets an equal contiguous range and the cross-rank
luminosity fold sums the ranks' partials in rank order, so the run is
repeatable at a fixed rank count and agrees with a single process to rounding
(the parity class below) rather than bitwise, while the tracked beam, which
never reduces, stays bitwise
(`history/multi_process_shard_option_2026_11_23.md`). Under a chunk-aligned
shard a divided TRACKING task reproduces the undivided one bit for bit in the
tracked beam and in the luminosity series (a per-turn sum folded on the fixed
chunk grid in chunk order); a strong-strong task is bitwise at one rank and, across rank
counts, in the parity class of `design/multi_process_policy.md`'s
consistency table in its collides, its tracked beams and its luminosity
series (the suite pins rtol 1e-12; measured 3.4e-15 in the luminosity and
1.1e-16 in the coordinates at two ranks against the single process,
2026-10-16 neighbour audit). A divided run's scalar diagnostics -- the moments table first -- agree to the
accumulation difference between one serial sum and P rank-ordered partial sums,
1.7e-14 at two ranks and 8.7e-14 at four, of order eps times the particle count
(`design/multi_process_policy.md`, "The CPU, MPI and CUDA consistency
statement"; re-measured 2026-10-14 on the crab cavity noise example, where the
worst column stays within 1.5e-12 scaled to its maximum, inside eps N = 4.4e-12
at N = 20000;
`history/crab_cavity_noise_mpi_benchmark_2026_10_14.md`, section 2).
Diagnostics that reduce the beam to scalars -- moment observers, beam position
monitors, loss counts -- reduce across the ranks, and rank 0 writes the one
output file. Per-particle output -- aperture loss rows, coordinate snapshots -- carries the
global particle id and is gathered onto rank 0, which writes the one file.
Still refused at more than one rank: task and line ACTIONS, which are
callbacks Octopus cannot reason about; observers on a `PredicateSchedule`,
whose predicate is user code and whose answer gates a collective every rank
must issue; and `:equal_count` slicing, which needs a global ordering of the
beam. Strong-strong tasks run divided on all four solvers
(`design/multi_process_policy.md`, campaign steps 3a-3c and 4a-4h), which is
what the strong-strong section below records in detail.

Measured on the 64-core, 128-thread box at the production point
(`history/multi_process_tracking_scaling_2026_09_04.md`): ranks beat threads
by 1.9x at the same width, 64 ranks of one thread against one rank of 64.
The best measured configuration is **64 ranks x 2 threads**, 61.9x over one
rank of one thread and 2.6x better than any single-process configuration.
Bind to cores: it costs nothing in speed and cuts the spread between the
fastest and slowest rank from 35% to 5%, and the slowest rank is what a turn
costs. Do not bind to hardware threads, which oversubscribes a rank that runs
more than one Julia thread.

```bash
OCTOPUS_BENCH_MPI=1 mpiexec -bind-to core -n 64 \
    julia --project=<env with MPI> --threads=2 profiling/benchmark_track_cpu.jl
```

Use `CUDAExecutionPolicy(device=nothing,
launch=CUDALaunchConfig(threads=256, blocks=:auto))` for CUDA storage.
`device=nothing` resolves from particle storage. Fused tracking resolves
`:auto` blocks from compiled-kernel occupancy and particle coverage; an integer
block count remains available for reproducible tuning. PIC-family thread
overrides live separately in `CUDAPICLaunchConfig` on `PICPoissonSolver`.
`GPUExecutionPolicy`, the deprecated CUDA compatibility adapter, was removed in
the API cleanup (owner decision 6, 2026-12-05): a call is refused by name with
the `CUDAExecutionPolicy` spelling written out.

The fused element tuple is a kernel argument. `@cuda` converts its arguments
with `cudaconvert`, which is `adapt(KernelAdaptor(), x)` and recurses through
a tuple element-wise via `Adapt.adapt_structure`;
`src/track/phase6d_track.jl` defines that method, whenever Adapt loads (a
CPU-only machine has it too), for `TurnModulated` (dropped to its realised
element) and for `CompositeLine`, `MisalignedElement` and `RefTilted`
(descending into what they hold, frame data carried as is), because Adapt's
default is the identity for a struct it does not know, and a wrapper nested
inside a container without such a method reaches the launch unconverted. A
`CUDA.cudaconvert` method on the wrapper alone is not reached inside the
tuple.

The kernel's arguments are capped: CUDA.jl refuses a launch whose argument
bytes (its kernel state, the converted representation, the converted line,
`turns` and the context) exceed the device's parameter limit, 32764 B on a
device of capability 7.0 or more with PTX 8.1 or more (4096 B otherwise).
`CUDALaunchConfig(segments = ...)` decides how a line is cut into fused
kernels (`docs/design/gpu_line_segments.md`): `:auto`, the default, launches
one kernel when the line fits, exactly today's route, and otherwise the fewest
segments that fit, filled in line order; `MaxSegment(elements = n)` and
`MaxSegment(bytes = b)` cap each segment; `SegmentCuts(...)` (positions or
placement selectors) and `SubLines(; level, per_segment)` cut a
`TrackingTask`'s line where named, resolved against its placements at its
compile and refused by name when they cannot be honoured (on a bare `track!`
and a `StrongStrongTask` they are refused outright). A segmented line runs, per
turn, each segment as the same fused kernel on its piece, in line order, on one
stream, under the turn's context, with its own occupancy-resolved block count.
The `:cuda_fused_launch` receipt records the rule, the segment starts and
bytes, the fixed bytes and the limit; a task's explicit cuts are on its
`:tracking_turn_timing` receipt. A segmented run is the one-kernel run's
arithmetic except where the device fuses an operation differently in a piece
(measured: a patch's or a pole face's radicand), a class of its own,
`_cuda_split_bound` ulps of a coordinate's scale per precision, judged at its
measured point (`validation/gpu_line_segments_split.jl`). Cutting costs
nothing measurable in Float64 and is faster in Float32 on the measured ring
(case L, 81 operations: 15.9, 10.1 and 7.2 ms a turn in one, two and four
kernels at a million particles).

A fused kernel's register use can leave fewer threads per block than the
device's ceiling (1024), which is all the policy checks when it resolves (on
the tree of 2026-12-08 before unit KR's rewrites, case L's 81 operations
compiled to 172 registers, 256 threads at most; a Gaussian strong beam's kernel
uses 166, a wrapped one's 234). Before a call's first launch every kernel it
will launch (each segment of a cut, each lifted strong beam, each wrapped one),
and before a task's turn every kernel of the turn's plan (a TrackingTask's
before its task-level actions run; a StrongStrongTask's every block of both
lines, before the turn's first launch), is held to its own maximum, and a count
above it is refused by name with that maximum and a count that launches, before
anything moves; it is never reduced behind the request. The strong-strong
collisions' kernels are capped at their own maximum instead (F-2).

For example, keep fused tracking at 256 threads with automatic blocks while
testing only PIC deposition at 128 threads:

```julia
policy = CUDAExecutionPolicy(
    launch=CUDALaunchConfig(threads=256, blocks=:auto),
)
solver = PICPoissonSolver(
    backend_configurations=(
        CUDAPICLaunchConfig(deposition_threads=128),
    ),
)
```

Unset PIC-family fields inherit `policy.launch.threads`. PIC block counts stay
topology-derived, and cuFFT remains library-managed. A CUDA PIC configuration
on CPU storage is reported as inactive and a non-default request warns before
tracking begins.

The public direct-tracking form is:

```julia
track!(rep, runtime_line, turns; policy=policy, context=TrackingContext())
```

It is the only public form: a positional policy and the backend-tag spelling
(`track!(rep, line, turns, CPUThreadsBackend)` or `CUDABackend` with
`threads`/`blocks`) were removed in the API cleanup (owner decision 6,
2026-12-05) and are refused by name with this keyword form written out.

`TrackingContext` carries turn and counter-RNG state. It does not select an
execution backend or launch geometry. `TrackingTask` and `StrongStrongTask`
resolve one policy at execution entry and propagate it through fused,
isolated, two-stream, and collision execution. A task also retains its next
absolute turn across successful `execute!` calls, so chunked execution is
equivalent to one continuous call for schedules, turn-dependent elements, and
counter-based stochastic tracking. Pass `start_turn=N` to `execute!` only when
an explicit reposition is required, such as restoring a checkpoint.

Turn-dependent elements are the `TurnModulated` wrap
(`src/elements/turn_modulated.jl`; design note `design/turn_modulation.md`).
The per-turn hook `update(elem, ctx)` is pure and type-preserving; each plan
segment holds its element or tuple in a `Ref`, the fast loop rebinds a local,
and the turn loop rebuilds the tuple every turn (the `@generated` literal-index
unroll `_update_line_unrolled` in `src/elements/turn_modulated.jl` since 2026-10-16;
the earlier `ntuple(..., Val(N))` form is history)
and stores it back, so no runtime object is mutated and, for the shipped
stateless rules (`WhiteNoise`, `PinkNoise`, `TurnTable`), the realised
element is a function of the absolute turn alone. The rule never reaches the
device: at launch `Adapt.adapt_structure` drops the wrapper to its realised
element, and `CompositeLine`, `MisalignedElement` and `RefTilted` descend
into what they hold, so a wrapper carrying a host table (not isbits) still
launches and the kernel sees only the realised element. A `TurnTable` that
cannot serve the window is refused by `execute!` before any turn runs and
before the stored turn advances; the strong-strong task checks the same
before its loop. Each `execute!` whose line holds a modulated element records
a `:turn_modulation` receipt and, with an artifact, the group
`/turn_modulation/<slot>` keyed by its `/execution` ledger row (both beams of
a strong-strong task), never rewritten; `turn_modulation_provenance(path)`
and `read(out, :turn_modulation)` read it back. The modulated kinds today
are the thin crab cavity and the thin RF cavity, each through its own rule
container (`CrabCavityNoise`, `RFCavityNoise`) over the shared slot protocol
(`_slot_rules`, `_turn_rule_values`) of `src/elements/turn_modulated.jl`.
The wrapper constructor enforces the key layout's bound: a `PinkNoise` on a
container with more than 64 slots (the pink component stride) is refused,
and slot labels are validated (non-empty, no '/', unique).

Use `configuration_report` to inspect requested and resolved policy, solver,
task, schedule, observer, and diagnostic settings. Reports distinguish
inheritance and inactive settings from resolution. For validation,
`with_execution_audit` records receipts at the actual worker, kernel, schedule,
buffer, solver, and output consumers without enabling production-time
synchronization.

## Current Counter RNG

`counter_philox4x32`, `counter_uint64`, `counter_uniform01`,
`counter_normal_pair`, and `counter_normal` provide a stateless counter-based
RNG for stochastic beam initialization and tracking kernels such as
`LumpedRad`. The current implementation uses
Philox4x32-10 plus Box-Muller normal generation. Values are keyed by:

```text
seed, turn, rng_id, particle_index, component
```

`rng_id` separates independent stochastic elements or streams. Internally,
`particle_index` and `turn` form the Philox counter, while `seed`, `rng_id`,
and `component` are mixed into the Philox key. The API is designed for CPU and
CUDA device code and avoids dependence on CPU thread count or CUDA block/thread
layout. `set_global_rng!(seed=..., method=...)` sets the Octopus global RNG
state, and `TrackingContext()` snapshots that state for stochastic runtime
elements.

Beam initialization uses the Octopus global counter RNG by default when `rng`
is omitted. The beam `rng_id` selects the consumer stream; `rng_id=0`
auto-assigns one with `next_rng_id!()`. Passing an explicit `rng` uses that
external RNG for convenience and ignores `rng_id` with a warning if nonzero. In
the current CUDA implementation, Octopus counter-RNG beam initialization
generates host values and transfers them to GPU storage.

One `rng_id` policy holds for every stochastic consumer -- `Beam`,
`LumpedRadSpec`, the turn-modulation rules (`WhiteNoise`, `PinkNoise`,
`SpectralNoise`) and `BPMObserver` (owner decision 2026-10-16, after the
crab-noise neighbour audit): `rng_id = 0`, the default, requests a fresh
stream, assigned at CONSTRUCTION by `next_rng_id!`; an explicit positive id
is recorded by `claim_rng_id!`, which the automatic sequence then skips when
it reaches it (the claim no longer raises the counter past the id, fix group
F of the same audit: an explicit `typemax(UInt64)` leaves the sequence
intact, and a claim of 1000 no longer moves the next fresh id to 1001), and
which warns -- never refuses -- when the id is already held in this process by
an auto-assigned consumer or by an explicit consumer of another class (the
warning names the id, both classes and the remedy: an id above the counter,
or 0). Explicit reuse of one id by one class is silent (the reproducibility
handle; placements sharing a stream within one task are warned by the task
constructor), as is every fresh id. Ids are `UInt64` wherever a consumer
stores one, up to `typemax(UInt64)`; a negative id is refused by name at
every consumer; the counter refuses by name only when the sequence itself
reaches `typemax(UInt64)`. The registry's memory is bounded: one entry per
DISTINCT explicit id, plus a 64 kB ring holding the consumer class of the
last 65536 automatic assignments (an older automatic id still warns when
claimed, its class reported as not retained); automatic ids need no table,
every id between the floor and the counter that is not explicit having been
issued by the sequence. The stream is assigned at construction and
not at compile on purpose: a knob change recompiles the line, and a stream
assigned at compile would move mid-run; a `:lumped_radiation` spec that still
carries `rng_id` 0 when it reaches `compile_runtime` (a raw
`ElementSpec{:lumped_radiation}` without the key, or a placement override
`rng_id = 0`) is refused there by name instead of drawing on stream 0. The
registry is process-wide: `reset_rng_id_counter!` resets the counter and
forgets every holder.

Beam optics use three-plane tuples `beta=(beta_x,beta_y,beta_z)` and
`alpha=(alpha_x,alpha_y,alpha_z)`, consistently with `Linear6DSpec` and
`LumpedRadSpec`. Emittance-based initialization applies the same Twiss
correlation in all three planes. A two-component Beam `alpha` and the Beam
keyword `sigma` were removed in the API cleanup (owner decision 6, 2026-12-05)
and are refused by name: give `(alpha_x, alpha_y, 0)` and
`emit = sigma .^ 2 ./ beta`. `ChromaticityKickSpec`
accepts either two- or three-plane optics tuples but consumes only their first
two components: its transverse phase advances depend on `pz`, while its `z`
update completes the six-dimensional symplectic map.

SplitMix64-backed comparison functions are also exposed as `splitmix_uint64`,
`splitmix_uniform01`, `splitmix_normal_pair`, and `splitmix_normal`. They use
the same counter tuple and are intended for validation and benchmarking against
Philox, not as the preferred production stochastic-tracking backend.

CUDA/cuRAND also provides Philox generators. Octopus currently uses its own
small Philox mapping for task-driven stochastic tracking so the same
`seed, turn, rng_id, particle_index, component` tuple is available in CPU and
CUDA fused kernels. A future CUDA-native Philox path may be useful for faster
GPU-only beam generation or stochastic workflows, but it should come with an
explicit reproducibility contract before replacing the current default.

## Current Strong-Strong Solver

`StrongStrongTask` tracks two live beams through ordinary tracking lines that
contain matching `StrongStrongCollision` markers. Internally, each line is split
at those markers so ordinary elements before, between, and after collisions can
still use fused tracking plans. Task output is the run artifact described in
`docs/design/run_artifact.md`. Each line compiles and binds exactly as a
`TrackingTask` line does, through the one `_bind_line_entries` (2026-10-19):
its RF cavities are surveyed against that line's own arc length (`ds_turn`,
a `harmon=` frequency), its apertures are bound to that beam's loss record
(`loss_record(task, 1)`, `loss_record(task, 2)`; `loss_summary(beam, task)`;
the artifact's `/losses/beam_<i>` groups), and a reference chain that does not
compose is refused with the TrackingTask's message. A collision that meets the
particles an aperture killed without `allow_lost_particles` refuses naming the
aperture, the beam and the remedy. The task's `loss_report` (default `true`,
the TrackingTask's switch; 2026-12-06) reconciles both beams once per
`execute!`, aperture or not, and reports per beam (silent when nothing was
lost, the `unattributed` warning either way); `false` skips that end-of-run
reduction.

On CUDA, matching non-collision line segments for beam 1 and beam 2 are launched
on separate CUDA streams and synchronized before the next
`StrongStrongCollision`. The collision remains the synchronization point:
pre-collision tracking for the two beams may overlap, then the solver runs only
after both beams reach the collision marker. CPU execution remains sequential.

The implemented solvers are `GaussianPoissonSolver`, `PICPoissonSolver`,
`SpectralPoissonSolver`, and `GaussianPICPoissonSolver`. All slice the beams
longitudinally, order slice-pair collisions by collision time, apply kicks to
both live beams, and return a luminosity estimate. All four run on
`CPUThreadsBackend` and `CUDABackend`, except `SpectralPoissonSolver`'s
`method=:grid_free` variant, which is CPU-only.
Use `LongitudinalSlicing(method=:normal_quantile, nslices=N)` for
equal-probability normal-distribution quantile boundaries based on the current
longitudinal mean/rms; this replaces manually constructing Gaussian
`positions`. A solver `slicing=...` value applies to both beams, while
`slicing1=...` and `slicing2=...` allow different slicing configurations for
beam 1 and beam 2.

Runtime observation is explicit and task-scoped. Pass
`diagnostics=StrongStrongDiagnostics(...)` to `StrongStrongTask`; controls
cover complete-turn timing, CUDA memory logging, PIC phase timing, Green-cache
statistics, and NVTX ranges. Read structured results with `turn_timings`,
`pic_phase_timings`, or `diagnostic_summary`. `TrackingTask` carries the
complete-turn timing half of that under the SAME keyword and the same accessor
-- `TrackingTask(line; record_turn_times=true)`, read back with
`turn_timings(task)` -- rather than a second spelling for one idea; it is
per-rank under MPI (no collective is issued inside a turn loop, so a reader
takes the max across ranks) and cleared at the top of every `execute!`. Detailed PIC phase timing inserts
synchronization and is not a production throughput measurement. Environment
variables in the shell example are convenience adapters; library runtime code
does not read them.

`GaussianPoissonSolver` uses a sliced soft-Gaussian field approximation. For
each slice pair, the source slice is represented by its transverse Gaussian
moments at the slice center; each field particle uses a per-particle drifted
source moment at its own collision point. It does not use left/right
field-slice boundary interpolation. The longitudinal kick, virtual-drift
Hamiltonians, moving-centroid term, slingshot contribution, and coupled
`sigma_xy` derivative are derived in
`docs/theory/beam_beam_longitudinal_kick.md`.
`GaussianPoissonSolver(batch_mode=:wavefront)` is the default scheduler on
BOTH backends. It groups dependency-ready non-overlapping slice pairs, reduces
all active source moments in one wavefront, then launches independent slice
kicks. Set `batch_mode=:sequential` for the one-pair-at-a-time fallback; the
two schedules agree bit for bit, because a batch repeats no beam-1 and no
beam-2 slice — each slice still meets its partners in collision-time order —
and the luminosity folds by position in that order rather than by arrival. On
CPU the batch is also what makes the multi-process collide cheap: one slice
pair at a time asks for its two slices' moments with its own collectives,
while a batch exchanges every slice it holds in one message per beam, and the
per-slice counts and shift-origin owners are hoisted out of the pair loop
entirely (1874 collectives per collide at 15x15 slices become 222). Set
`include_sigma_xy=true` when the full coupled transverse source covariance,
including the longitudinal derivative of the rotated principal axes, is part
of the model.

`PICPoissonSolver` deposits particles onto a transverse grid, solves the open
2D Poisson problem with zero-padded FFT convolution, interpolates the grid
field back to particles, and supports `:CIC` and `:TSC` deposition. For each
directed source-field slice interaction, PIC evaluates the source slice at the
field slice left and right longitudinal boundaries, then interpolates the kick
for each field particle according to its own longitudinal coordinate. Each beam
alternates as source and field for every slice pair.
By default PIC applies the transverse kick, the potential-difference
longitudinal kick, and the matching virtual-drift `pz` terms used by the
Hirata-map form of the PIC algorithm. Set
`PICPoissonSolver(longitudinal_kick=false)`, or
`OCTOPUS_PIC_LONGITUDINAL_KICK=0` in the strong-strong test harness
(`test/examples/strong_strong_tracking.jl`), to use a
transverse-only map.
`PICPoissonSolver(batch_mode=:wavefront)` is the default slice-pair schedule on
BOTH backends and groups ready, non-overlapping slice pairs with
`collision_pair_batches`. On CPU a batch is the pair-level parallelism: each
pair of a batch runs on its own workspace, up to the policy's worker count (a
one-worker pool still runs the batches, one pair at a time, with the inner maps
handed the whole pool). In CUDA PIC, wavefront mode gathers
every active slice in a batch, solves all `4 * batch_size` source-boundary
field problems in one batched cuFFT stack, applies the non-overlapping kicks,
then scatters the batch back before moving to the next dependency frontier.
Use `PICPoissonSolver(batch_mode=:sequential)` for the one-pair-at-a-time
reference; the two schedules agree bit for bit. Under
`MultiProcessExecutionPolicy` the PIC collide divides across the ranks (each
rank deposits its own particles, the charge grid is all-summed before every
field solve, the mesh extents and the kick scale are the beam's; every CPU
option route runs divided, the mesh Green cache included, since every
rank holds the same cache); on the `:slice_pair` mesh the particles are laid
out by slice for the collide and every pair is point-to-point between the
ranks holding its two slices, run by an event loop where a slice spans a
group of ranks and batch by batch where a rank holds whole slices (the two
are bit-identical, and the choice is a measured rule); the node and
source-slice meshes exchange per pair.
Gaussian-PIC divides on the same transport (its slice moments folded from
each part's shifted sums, its Gaussian subtracted on the plane's owner).
Spectral divides on two routes, because it has two collides: the 6D map
(`longitudinal_kick=true`, the default) is order-dependent and takes the same
slice-aligned transport, with the FIELD slice's group head folding the two
drifted deposits and solving them, while the transverse-only map is
order-free and stays on the home layout (one all-sum for every source slice's
plane, a second for the dealt mesh solves, and the luminosity's folded
deposits). The sliced route runs one of TWO loops over the same stages and the same
messages -- a batch-at-a-time walk and an event loop over the pair dependency
graph -- which are bit-identical and chosen by the layout: groups wider than
one rank get the event loop, whole slices keep the batched walk.
`_SPECTRAL_SLICED_LOOP` overrides that for a measurement or a pin. The
`:spectral_pair_schedule` receipt names what ran: `exchange=:sliced`, `:home`,
or `:none` for an undivided run, and `schedule=:batched`/`:dataflow`/`:none`; the receipt
has one key set on every route and both backends (`_spectral_pair_schedule_receipt`, fix
batch 4b of 2026-10-22, F-39: the CUDA routes carried five keys where the CPU ones carried
eight), a CUDA run reading `ranks=1`, `exchange=:none`, `schedule=:none`. On the sliced
route a pair's four solves -- two directions times the two drifted planes --
are dealt across the field slice's group rather than pinned to its head, so
every rank of a run solves once a slice spans more than one rank. Two ceilings
sit above that: `4 * min(n1, n2)` is the most a wavefront batch can OFFER, and
`2 * (number of groups)` is the most it can PLACE, since a group takes at most
two solves per direction however wide it is -- the second is the tighter one
past thirty-two ranks. Raising `nslices` raises both and is NOT a speed knob:
the collide runs `2 * nslices - 1` batches in sequence, and measured at
sixty-four ranks the wall tracks that chain rather than the work (8 slices
27.1 ms, 15 slices 42.0, 30 slices 225.6). The mesh width is
its own lever: a DST-I over `N` interior points has logical size `2(N + 1)`
and FFTW is fast only when that is smooth, so `grid=(256, 256)` costs 8.8x
`grid=(255, 255)`; `_spectral_note_grid_size` records a
`:spectral_grid_transform` receipt and warns, naming the nearby smooth width, from BOTH
workspace constructors -- cuFFT pays the same tax (a whole CUDA solve 2.7x at (256,256)
against (255,255), measured 2026-10-18), and until fix batch 4b (F-34) only the CPU
constructor said so. The spectral box-coverage events -- charge a deposit clips at the
wall on either backend, a `:grid_free` source or field point outside the box -- each
record a `:spectral_box_coverage` receipt beside their budgeted warning (F-36, F-35), and
a `:grid_free` field point past the wall gets zero field, the `:grid` convention, instead
of the odd extension's mirrored image. No solver in
the roster refuses at more than one rank; `_solver_divides` is a
deny-by-default tripwire, so a solver added later refuses until it is
divided.
`StrongStrongPICMultiProcessConsistencyContract` states the three-way claim
(CPU against MPI per rank count, CPU against CUDA, MPI against CUDA by
composition) and needs a launcher command to run its MPI legs.
`interaction_grid=:source_slice`
cannot batch (its mesh is a union over the partner beam taken at the source
slice's first use), so it runs sequentially whatever `batch_mode` says and the
configuration report marks the option inactive. Every route records a
`:pic_pair_schedule` receipt whose `batch_mode` is the schedule that ran beside
the request in `requested`, and whose `device` says whether the particle maps
ran as device kernels (`true` on the CUDA routes, where `inner_workers` is 0
because no host worker runs them); `GaussianPICPoissonSolver` shares all of
this.
`PICPoissonSolver(luminosity_schedule=EveryNSteps(step=N))` computes PIC
luminosity only on scheduled turns while still applying beam-beam kicks every
turn. Use `AtTurns(Int[])` to disable luminosity computation. Skipped
luminosity evaluations return `NaN` internally, but `StrongStrongTask` writes
no row for those turns in the run artifact's luminosity channel
(`docs/design/run_artifact.md`). An evaluated result that is genuinely
`NaN` is still written. In `test/examples/strong_strong_tracking.jl`, use
`OCTOPUS_PIC_LUMINOSITY_EVERY=N`; `0` disables luminosity computation.
PIC luminosity deposits both slices at their common centroid plane and
evaluates `sum(Q1 .* Q2) / (hx * hy)`. Set
`luminosity_deposit_method=:CIC` or `:TSC` to select its deposition method;
the default `nothing` inherits the force `deposit_method`. A
`luminosity_grid=nothing` setting inherits the force-grid dimensions but uses
a separate luminosity workspace. The CUDA indexed wavefront path retains one
3D luminosity-grid pair per active wavefront and
uses block-local overlap sums followed by a final device reduction, avoiding
contention on one global scalar. Bounds and deposits remain pair-specific
because flattening slice index vectors and segmented device bounds were slower
in the production-size benchmark.
If a diagnostic run produces a zero-width field slice, the current
implementation uses equal left/right interpolation weights for that slice
and sets its longitudinal potential-gradient scale to zero instead of dividing
by zero.
For CPU threaded execution, PIC deposition uses per-thread local charge grids
followed by a deterministic reduction, avoiding concurrent writes to the same
grid cell. In `StrongStrongTask`, the CPU path retains its PIC workspace and
mesh Green cache in the task runtime cache across turns. Standalone
`collide!` calls use temporary per-call state. The CPU workspace reuses a
charge-grid, spectral work array, in-place FFTW plans, and left/right field
arrays across all directed slice interactions. It computes virtual-drifted
source bounds in the source scan and deposits drifted source coordinates
directly, avoiding separate source left/right coordinate arrays. It also reuses the
Green-function FFT between the left and right source-boundary solves within
one directed slice interaction. `PICPoissonSolver(green_cache=true)`, the
default, persists the Green FFTs across turns, one entry per mesh the
`interaction_grid` defines: per slice pair and direction under `:slice_pair`
(two Green FFTs per slice pair, each reused for the left and right
source-boundary charge solves), per source slice and direction under
`:source_slice`, and per source slice, direction and node under `:node` (the
key `(i, b, dir)`: per direction the source beam's slices times the other
beam's nodes, `nslices1 * (nslices2 + 1) + nslices2 * (nslices1 + 1)` in all; every
node mesh is decided at collide start from the turn-start boxes it was always
sized from, and on a multi-process run from the exchanged ones, so every rank
holds the same cache), each reused while the current source and field domains
still fit inside the cached grids. Use `green_cache=false` for an uncached
reference. (The spellings `green_cache=:slice_pair` and `:none` were removed
with the switch, owner decision 19 of 2026-12-05, and are refused by name.)
Set `StrongStrongDiagnostics(cache_stats=true)` to print cache hits, misses,
and hit rate for PIC runs.

CPU execution supports the implemented slicing methods. CUDA execution supports
the same public slicing methods for `GaussianPoissonSolver` and
`PICPoissonSolver`; equal-area uses GPU mask/count reductions with host-side
boundary interpolation, and equal-count currently uses host-side sorting to
construct boundaries before returning to GPU reductions and kick kernels.

CUDA `GaussianPoissonSolver` mirrors the no-interpolation soft-Gaussian path.
CUDA `PICPoissonSolver` uses atomic grid deposition, CUDA FFT convolution, GPU
Green-function construction, GPU finite-difference field construction, and GPU
interpolation/kick kernels. CUDA PIC computes drifted source/field bounding
boxes with fused CUDA reductions and computes drifted source coordinates
directly in the deposition kernel. Within one directed slice interaction, CUDA
PIC builds one Green FFT and reuses it for the left and right source-boundary
solves, matching the CPU implementation and the
reference PIC algorithm. For each slice-pair, CUDA slicing builds per-slice GPU
index vectors. The CUDA PIC path
uses those indices to gather the two active slices into compact GPU coordinate
buffers for that slice-pair, then scatters the updated slices back immediately.
This keeps peak memory bounded by the active slice-pair instead of retaining all
slices for the whole collision. For the default longitudinal PIC map, compact
PIC buffers store `x`, `px`, `y`, `py`, `z`, and `pz` so the field-particle
longitudinal kick can be scattered back. If
`PICPoissonSolver(longitudinal_kick=false)` is used, the CUDA compact buffers
omit `pz`. In sequential PIC mode, each slice-pair solves the four independent
source-boundary field problems as one batched cuFFT over a `(2nx, 2ny, 4)`
charge stack. In wavefront PIC mode, the stack grows to
`(2nx, 2ny, 4 * batch_size)` for the current dependency frontier. Use
`PICPoissonSolver(cuda_wavefront_fft=false)` to fall back from
wavefront-level batching to per-pair batched FFTs, or
`PICPoissonSolver(cuda_batch_fft=false)` to fall back to the previous
four-stream field-solve path. The default CUDA PIC indexed wavefront path skips
compact slice gather/scatter. It
computes drifted bounds from full beam arrays using slice index vectors,
deposits directly from those indexed particles into the wavefront charge stack,
keeps the same large batched charge FFT and Green FFT path, and applies kicks
back to the original beam arrays by particle index after the fields are solved.
The corrected 30-turn compact/indexed comparison agrees to printed precision.
Use `PICPoissonSolver(cuda_indexed_wavefront=false)` to keep the compact path
as a production comparison switch.
The CUDA PIC
workspace reuses its field streams, luminosity stream, synchronization event,
charge grids, batched charge/field arrays, wavefront charge/field arrays, and
luminosity grids through the `StrongStrongTask` runtime cache across turns.
Wavefront storage is reserved once at the largest dependency frontier and
smaller frontiers use exact-shape prefix views. The runtime cache therefore
retains one standard maximum-capacity workspace, plus one separate node
workspace only when node or quadratic interpolation needs it; retained device
storage scales with the largest frontier rather than the sum of all frontier
sizes.
Its runtime-cache identity includes the CUDA device, so reusing a task after an
explicit device change allocates device-local state instead of retaining arrays
and streams from the previous device.
The persistent PIC Green FFT cache's reuse defaults are
`green_cache_min_ratio=0.50` and `green_cache_growth=0.25`, matching the July
2026 long-run timing tests that kept rebuilds low (the knobs were
`slice_pair_green_min_ratio` and `slice_pair_green_growth` until plan step 5;
the old names are refused by name). `green_cache_growth=0` is exact reuse: an
entry is reused only for the same mesh, so the result is the uncached one bit
for bit on the CPU, and the ratio is not read. Define them directly in the solver, for example
`PICPoissonSolver(green_cache=true, green_cache_min_ratio=0.50,
green_cache_growth=0.20)`. The strong-strong test harness
(`test/examples/strong_strong_tracking.jl`) also maps
`OCTOPUS_PIC_GREEN_CACHE_MIN_RATIO` and
`OCTOPUS_PIC_GREEN_CACHE_GROWTH` into these constructor keywords for
command-line convenience (the old `OCTOPUS_PIC_SLICE_PAIR_GREEN_*` variables and
the `OCTOPUS_PIC_GREEN_CACHE` words `slice_pair` and `none` are refused by
name; the switch reads `true` or `false`). Solver option
scope, defaults, and dependencies are available
programmatically through `solver_option_schema(PICPoissonSolver)` and as a
readable summary through `solver_help(PICPoissonSolver)`. Use
`solver_configuration(solver)` or `solver_help(solver)` to inspect configured
values and resolved inherited luminosity settings. CUDA-only options are
explicitly marked with `supported_backends=(CUDABackend,)`.
CPU/CUDA
consistency is covered by `StrongStrongPICBackendConsistencyContract`, on the
`:slice_pair` and `:node` interaction grids (its `interaction_grid` field, plan
step 5b; `:source_slice` has no CUDA route and is a `:failed` result); the
cache remains an accuracy/performance tradeoff relative to an uncached solve,
so compare luminosity, RMS, cache hit/build counts, and wall time against
`green_cache=false` for new production studies. The held mesh biases the
luminosity: at the strong-strong example's production point (1M electrons,
400k protons, 15 slices, 1124 turns, five seeds, the CPU), the default cache
(`green_cache_growth=0.25`) against an uncached run on the same effective
cells (87 x 100, read from `/pic_mesh_cells`) gives a mean luminosity
0.099 % higher (t = 19.5 over the seeds), a turn-to-turn spread 3.9 % smaller
and a luminosity drift per 1000 turns 4.2 % smaller, while the proton tune
footprint agrees to 4e-6 (0.05 % of the beam-beam tune shift) and the electron
footprint and the coherent dipole spectrum are not resolved apart (plan step
8, `history/gpu_segments_2026_12_08.md`, unit ST; the table in
`history/gpu_segments_2026_12_08_evidence/green_cache_field_summary.log`). A
luminosity compared at the 1e-3 level therefore names its cache setting. In CUDA wavefront mode with
`green_cache=false`, PIC also
builds the wavefront Green functions as a two-plane-per-slice-pair stack and
runs a batched Green FFT. The charge FFT and inverse FFT are already batched
over the wavefront charge stack.
Standalone
`collide!(solver, beam1, beam2, CUDABackend)` calls still allocate a temporary
workspace for that call.
The luminosity grid deposition/reduction reads only the old compact slice
buffers. In CUDA wavefront mode, scheduled luminosity uses the validated
per-pair formula. Luminosity runs synchronously because measured Julia
task/stream overhead outweighed the available overlap on the tested path.
Compact slice operations use mask-free CUDA
kernels and reuse fixed-size PIC grid work buffers within a collision.
Stream/event ordering replaces the previous global synchronization before
launching independent field solves. Set
`PICPoissonSolver(cuda_async=false)` to use the sequential CUDA PIC path.
Set `OCTOPUS_PIC_BATCH_MODE=wavefront` in the strong-strong test harness to run the
CUDA PIC wavefront scheduler, or pass `batch_mode=:wavefront` directly to
`PICPoissonSolver`.
CUDA PIC performs adaptive CUDA memory-pool cleanup for temporary arrays. By
default, it checks memory pressure every 16 slice-pairs and reclaims only when
free GPU memory is below 12% of total memory.
This CUDA PIC path is still dominated by deposition and FFT costs for dense
beams; binned or tiled deposition may be needed later to reduce atomic
contention.

`SpectralPoissonSolver(longitudinal_kick=true)` uses the same slice-boundary
synchro-beam structure as the PIC path: drift each source slice to the field
slice's left/right collision planes, interpolate the two transverse fields to
each field particle, apply the potential-difference `pz` kick, and reverse the
field-particle virtual drift. `longitudinal_kick=false` retains the original
transverse-only spectral map for validation and speed comparisons.
`SpectralPoissonSolver(batch_mode=:wavefront)` (the default) runs the CPU 6D
pair loop in conflict-free batches on a pool of workspaces;
`batch_mode=:sequential` runs one pair at a time in collision-time order, and
the two agree bit for bit because each pair's luminosity is written by its
position in the collision order and folded in that order whichever schedule
ran. The keyword is inert with `longitudinal_kick=false` (the transverse-only
map is order-free) and on CUDA, whose route solves every pair through one
workspace and always runs in collision-time order; both show as inactive in
the configuration report, and every route records a `:spectral_pair_schedule`
receipt.
For `method=:grid`, `grid=(Nx, Ny)` names both the interior collocation mesh and
the retained sine modes solved by the DST/DCT path. For `method=:grid_free`, no
mesh is allocated; `grid=(Nx, Ny)` is only the direct sine-mode count.
For `method=:grid`, FFTW/cuFFT plans are reusable across slice pairs because the
DST/DCT transforms depend only on `(Nx, Ny)`. The spectral mode-Green array
`1/(alpha_l^2 + beta_m^2)` depends on the shared adaptive box and is reused
until that box changes. The CPU grid path uses a per-worker workspace pool; the
CUDA grid path caches workspaces by CUDA device, grid, and scalar type. Both
caches hand out exclusive leases: concurrent collisions receive independent
mutable FFT buffers, while sequential calls reuse the same plans and arrays.
CUDA lease reuse is ordered with a stream event, without a host-side device
synchronization.
`method=:grid_free` is CPU-only and uses direct mode coefficients as a
deposition-error-free reference path; it is not intended for production flat
beams at `grid=(128, 1024)`.

## Current GPU Validation Notes

CUDA validation requires a GPU that is visible to the Julia process. In some
execution environments, CUDA.jl may be installed while no device is visible.

Useful diagnostics:

```julia
import CUDA
CUDA.functional()
CUDA.has_cuda_gpu()
```

and, from the shell:

```bash
nvidia-smi
```

If `CUDA.functional()` is false or `nvidia-smi` cannot see a device, report the
environment limitation instead of treating it as an Octopus tracking failure.
For multi-GPU runs, place each beam on the intended device and use
`CUDAExecutionPolicy(device=N)`. The requested device must match every
coordinate array in the tracked representation.

## Measured Production Timings

Full record with the case definitions, every solver's constructor options and
the method:
[`history/production_benchmark_2026_09_06.md`](history/production_benchmark_2026_09_06.md).
Seconds per turn on one 128-core node with one RTX 4500 Ada, 200-turn runs
averaged over turns 100-200; strong-strong at 2.56M electron / 1.024M proton
macroparticles with 15 slices, weak-strong at 1.024M.

| case | CPU 16 threads | CPU 64 threads | MPI 8r x 8t | MPI 16r x 8t | CUDA |
|---|---|---|---|---|---|
| strong-strong, soft-Gaussian | 3.11 | 2.64 | 1.13 | 0.77 | 0.24 |
| strong-strong, PIC | 4.46 | 4.98 | 1.85 | 1.56 | 0.34 |
| strong-strong, spectral | 4.73 | 5.67 | 3.39 | 1.79 | 0.53 |
| strong-strong, Gaussian-PIC | 7.38 | 8.43 | 5.21 | 3.76 | 0.68 |
| weak-strong tracking | 0.47 | 0.64 | 0.15 | 0.09 | 0.038 |

Three readings the table is there to support. CUDA wins every case on both
tasks -- 8.8x to 13x the best CPU-threads time -- and holds a standard
deviation of milliseconds where the CPU arms scatter by tenths of a second.
Sixty-four threads in ONE process is slower than sixteen for every solver but
the soft-Gaussian, and for weak-strong tracking too, which is the whole
argument for dividing across ranks rather than adding threads. And MPI is what
takes the CPU past one socket: 16 ranks of 8 threads beat the best threads-only
arm on every row, by 2.0x to 5.2x.

Two caveats travel with the numbers. The 64-thread weak-strong entry (0.64 s)
is the production benchmark's fitted slope; that benchmark's reading that the
arm's rate "climbs from 0.31 to 0.82 s a turn" across one run was RETRACTED
on 2026-09-07 (`history/weak_strong_64thread_lead_2026_09_07.md`: the
per-turn rate had been differenced from SEPARATE whole-process wall times on
a shared node, and replicating that protocol gives one series that falls and
one that climbs; the instrumented re-run
`history/weak_strong_rerun_instrumented_2026_09_07.md` measures both arms as
step functions, not drifts). And the PIC CUDA mean carries one 2.2 s stall in
an otherwise 0.31 s window. Both are stated where they are measured.

## Current Limitations

- Contract execution is not yet automatic in `execute!`.
- Analyses are defined architecturally but not yet executed by tasks.
- `Phase6DRep` is the only implemented particle representation.
- Strong-strong CUDA equal-count slicing currently constructs boundaries with
  a host-side sort.

## Nightly Full-Suite Gate (GPU machines)

CI has no GPU, so the CUDA half of the suite executes only where someone
runs it — the repository's dominant recorded failure class ("correct
check, never executed"). `test/nightly_suite.sh` is the standing
counterweight: the exact CI gate invocation, run nightly from the user
crontab, appending one date/commit/testsets/verdict/exit row per run to
`~/.octopus_nightly/status.tsv` and keeping the last 14 logs beside it.

The gate is **opt-in, per machine**: the script is inert repository
content, and cloning, `Pkg.add`, or `Pkg.test` never installs it — it runs
only where someone has added the crontab entry by hand
(`47 2 * * * .../test/nightly_suite.sh`). On a machine that carries the
gate, check `column -t ~/.octopus_nightly/status.tsv | tail` before
trusting a "the suite is green" claim — a FAIL row or a stale date is the
signal. On any other machine, the absence of `~/.octopus_nightly/` simply
means the gate is not installed there.

**Currently installed nowhere.** It ran on the RTX 4500 Ada box from
2026-08-05 (first row PASS at 151 testsets) until 2026-08-07, when the
crontab entry was removed at the system manager's direction — scheduled
long-running jobs are not permitted on that box. The two FAIL rows of
2026-08-06/07 (exit 143/137, external SIGTERM/SIGKILL around 02:47) were
the manager's kills, not suite failures; `status.tsv` keeps them as the
honest record. Until the gate has a permitted home, the CUDA half of the
suite executes only when someone runs the CI invocation by hand — which
returns that half to the "correct check, executed only on demand" state
this section exists to warn about, so run it before trusting cross-backend
claims.
