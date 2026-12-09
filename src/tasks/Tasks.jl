export TrackingContext, TrackingTask, execute!, luminosity, loss_record,
       tracking_task_option_schema

"""
    luminosity(elem, ctx, rep)

Per-element luminosity hook. Non-beam-beam elements return `0.0`; beam-beam
elements report the luminosity stored during diagnostic tracking.
"""
luminosity(elem, ctx::TrackingContext, rep) = 0.0
luminosity(elem::Union{ThinStrongBeam,GaussianStrongBeam}, ctx::TrackingContext, rep) =
    elem.last_luminosity

"""
    ReportedSharing(rng_ids::Set{UInt64}, digests::Set{UInt64})

What a task's constructor named in its two sharing warnings over the SPEC
layer -- the stream ids of `_warn_duplicate_turn_modulation_streams` and the
table digests of `_warn_duplicate_turn_tables` -- kept on the task
(`TrackingTask.reported_sharing`, `StrongStrongTask.reported_sharing`) and
read by the equal-digest check over the RESOLVED line
(`_warn_resolved_duplicate_tables`, once per compilation), which skips a
digest group whose every site the constructor already covered: a table slot
whose spec-level rule is the table with that digest when the digest was
named, or a stochastic rule (`SpectralNoise`) whose `rng_id` was named. One
cause, one warning: one spec placed twice, two offline copies of one table,
and two `SpectralNoise` rules sharing an explicit id on two elements were
warned about at construction and again at the compile-cache fill (2026-10-16
neighbour audit, U8-16, and fix B's open point). Values rather than spec
identities, because an overridden placement compiles a fresh merged spec at
every walk, so an identity recorded at construction would not be found at the
compile; and what the constructor did NOT see -- a rule added by a
post-construction `set_param!`, a `SpectralNoise` beside its offline twin --
is not in the memo and still warns.
"""
struct ReportedSharing
    rng_ids::Set{UInt64}
    digests::Set{UInt64}
end
ReportedSharing() = ReportedSharing(Set{UInt64}(), Set{UInt64}())

# Mutable storage has a stable object identity and can be held weakly.
# Immutable array wrappers (notably SubArray) may be boxed afresh when passed
# to WeakRef; that otherwise-unowned box vanishes at GC although the beam is
# still alive. Retain such wrappers, and their parents, until the binding is
# cleared or replaced. Both owner forms intentionally expose `.value`.
struct _RetainedCoordinateOwner{A}
    value::A
end
_coordinate_storage_owner(array) = ismutabletype(typeof(array)) ?
    WeakRef(array) : _RetainedCoordinateOwner(array)

"""
    TrackingTask

Workflow for tracking one or more element specs through a phase-space
representation. Each element spec owns its selected tracking method. The
execution policy is inferred from particle storage by default or supplied
explicitly to select CPU concurrency or CUDA launch configuration.

Typical use:

```julia
line = (
    CrabDispersionSpec{Float64}(zeta1 = 0.1),
    MomentumDispersionSpec{Float64}(eta1 = 0.2),
)

rep = Phase6DRep([1.0], [2.0], [3.0], [4.0], [5.0], [6.0])
task = TrackingTask(line)
execute!(task, rep; turns = 1)
```

Put scheduled observers/actions directly in the line when location matters.
Task-level hooks run at turn boundaries.
"""
struct TrackingTask <: AbstractTask
    elements::Tuple
    policy::Union{Nothing,AbstractExecutionPolicy}
    actions::Tuple
    observers::Tuple
    contracts::Vector{DataType}
    analyses::Vector{DataType}
    next_turn::Base.RefValue{Int64}
    runtime_entries_cache::Base.RefValue{Any}
    plan_cache::Dict{Any,Any}
    loss_report::Bool
    loss_record::Base.RefValue{Any}
    # The run artifact (docs/design/run_artifact.md): the one-HDF5-per-task
    # sink. For a weak-strong task it carries the per-strong-beam luminosity
    # channel, the /losses group and the execution ledger.
    artifact::Union{Nothing,RunArtifact}
    # Which rep `loss_record` was built for. A `LossRecord` is "one per beam"
    # by its own docstring, but the reuse test compared only shape (count
    # length, backend, slot eltype, slot width), so a second beam of the same
    # size silently inherited the first beam's cumulative counters and
    # per-particle slots (2026-08-05_b audit, U15-5). Mutable arrays are held
    # weakly. Immutable storage wrappers and their parents must be retained
    # until replacement: a weak reference to their temporary box dies while
    # the user's beam is still live.
    loss_owner::Base.RefValue{Any}
    # Per-turn wall-clock timing (2026-09-07), the `TrackingTask` twin of
    # `StrongStrongDiagnostics.record_turn_times`. Same keyword, same meaning,
    # same accessor (`turn_timings`) -- one keyword, one meaning, now on both
    # tasks. It is NOT a `StrongStrongDiagnostics` field: five of that struct's
    # six options have no consumer on this path, and `_warn_inactive_diagnostics`
    # filters on backend rather than on task, so a `TrackingTask` handed
    # `pic_timing=true` would accept it in silence -- the silently-ignored
    # non-default request AGENTS.md names first.
    record_turn_times::Bool
    turn_times::Vector{Float64}
    # Which route produces the per-element luminosity (2026-09-08).
    # `:isolated` lifts the strong beam out of the fused traversal into its own
    # segment, which is the only way it was ever measured; `:fused` folds it
    # inside the single fused pass. Same number either way -- bit-identical, by
    # reusing the isolated path's partition and fold order -- so this is an
    # execution choice, not a physics one.
    luminosity_tracking::Symbol
    # What the constructor's sharing warnings named, read by the resolved-line
    # equal-digest check so one cause warns once (`ReportedSharing`; 2026-10-16).
    reported_sharing::ReportedSharing
    # Capture state is independent of compilation and plan caches. In particular,
    # a knob update must not silently redefine the reference for noise trials.
    phase_space_reset::Base.RefValue{Any}
    # Frozen particle labels survive disposable compile and execution plans.
    particle_tunes::Base.RefValue{Any}
    # Admission and explicit state clears share one atomic owner, including
    # the interval before either feature's per-window state is prepared.
    execution_guard::Threads.Atomic{Int}
    # The machine the task was given, by spelling (the machine description,
    # design D14; stage 4, 2026-11-25): `Machine(lattice)` for
    # `TrackingTask(lattice)`, the `machine` option's machine when one is given
    # (API migration stage 5, ruling 30: provenance only, never selection),
    # and `nothing` for a tuple, a vector or a bare `BeamLine`, which carry no
    # lattice context to snapshot. Read by `prepare_run_artifact!` alone: when
    # a machine is present its TOML snapshot (`machine_toml`) is embedded in
    # the run artifact's `/execution` ledger row and its bulk tables under
    # `/machine_tables`, so `read(out, :machine)` and `read_machine(out)` give
    # the description back; a task built from tuples records an empty text
    # and those readers refuse by name with the lattice spelling as the remedy.
    # The tracking itself never reads it (`_element_tuple` fixed the
    # placements), so the field changes no result and no kernel.
    machine::Union{Nothing,Machine}
    description_boundaries::Union{Nothing,Vector{Tuple{LineEntry,String,Any}}}
    # The rendered snapshot of `machine` -- its text, digest and bulk tables
    # keyed on the knob and spec epochs -- kept by `_ra_machine_snapshot` so
    # the artifact renders and digests the machine once per distinct machine
    # state rather than once per `execute!` (R9 of
    # docs/design/machine_description_followups.md, 2026-11-26). `nothing`
    # until the first prepare; never read by the tracking.
    machine_snapshot_cache::Base.RefValue{Any}
    # Whether `elements` holds an accelerating cavity (`_has_accelerating_cavity`,
    # a spec walk), fixed at construction: the tuple of specs is immutable and a
    # kind cannot change by mutation, so the single-pass refusal of
    # `_execute_tracking_window!` reads this flag instead of re-walking the
    # line at every `execute!` (R8c of the follow-ups note, 2026-11-26, closing
    # the audit's C-3: 416 B per call for a lattice's placements, through
    # `Any`-typed specs). The ramp campaign (R7) rewrites the refusal itself.
    has_accelerating_cavity::Bool
    # The task's source-lattice slot (API migration stage 5, rulings 28-35): the `Lattice` the
    # task was built from, the object itself, or `nothing` for a tuple, a vector, a bare line or
    # an element. `execute!(task)` resolves the slot's attached beam on each call; the
    # provenance `machine` above records and never selects.
    source_lattice::Union{Nothing,Lattice}
    # The weak-strong channel labels whose clash this task already warned about
    # (`_weak_strong_channels`), `nothing` until one is: one cause, one warning
    # per task, on rank 0 (plan step 9, review lead R1-6: the warning fired on
    # every rank at every `execute!` of one task). The labels, not a flag, so
    # a clash a later `set_param!` makes is a new cause and warns.
    reported_channel_clash::Base.RefValue{Any}
end

"""Routes `luminosity_tracking` accepts."""
const _LUMINOSITY_TRACKING_ROUTES = (:isolated, :fused)

"""
    configuration_report(task::TrackingTask)
    configuration_report(task::TrackingTask, nothing)
    configuration_report(task::TrackingTask, beam::Beam)
    configuration_report(task::TrackingTask, rep::Phase6DRep)

The task's configuration for the beam it would track. With no beam (or
`nothing`, as `execute!(task, nothing)` takes it), the beam
`execute!(task)` tracks: the attached beam (`lattice.beam`) of the `Lattice`
the task was built from, resolved through the one helper `execute!(task)`
uses, with its refusals and their text (a task built from a tuple, a vector or
a bare line has no default; a lattice with nothing attached gives none; owner
decision 9b, 2026-12-05). The report is then the explicit one,
`configuration_report(task, beam)`, which is `configuration_report(task,
beam.rep)`: the policy entries resolved for that storage, the task-level hooks
and their schedules, the output entries, and the spec-level binding.
"""
configuration_report(task::TrackingTask) =
    _with_default_beam(beam -> configuration_report(task, beam), task)
configuration_report(task::TrackingTask, beam::Beam) = configuration_report(task, beam.rep)
configuration_report(task::TrackingTask, ::Nothing) = configuration_report(task)   # as `execute!(task, nothing)`

function configuration_report(task::TrackingTask, rep::Phase6DRep)
    policy = task.policy === nothing ?
        (_infer_backend(rep) === CPUThreadsBackend ? CPUThreadsExecutionPolicy() : CUDAExecutionPolicy()) :
        task.policy
    action_reports = Tuple((
        action=Symbol(nameof(typeof(item.action))),
        schedule=configuration_report(item.schedule),
    ) for item in task.actions)
    observer_reports = Tuple((
        observer=configuration_report(item.observer),
        schedule=configuration_report(item.schedule),
    ) for item in task.observers)
    # The output entries (2026-10-16 fix batch, S4-10): the artifact entry is
    # the strong-strong report's, built by the one helper, and `loss_report`
    # is the task's own output option; both name the `:tracking_output`
    # receipt their schema entries declare.
    return (policy=configuration_report(policy, rep),
            actions=action_reports, observers=observer_reports,
            output=(_ra_artifact_entry(task.artifact, :tracking_output),
                    ConfigurationEntry(:loss_report, task.loss_report, task.loss_report, :resolved,
                        task.loss_report ?
                        "the loss accounting is reconciled and reported" :
                        "the loss reconciliation is skipped: no unattributed warning, no " *
                        "summary in the artifact's /losses group",
                        :tracking_output)),
            record_turn_times=task.record_turn_times,
            luminosity_tracking=task.luminosity_tracking,
            # The spec-level half of the binding, stated before the run (the
            # strong-strong report's `binding` twin): the aperture count and
            # the inert collision markers the line holds (R2, 2026-11-26); the
            # surveyed cavities and the circumference need the compile and are
            # on the `:tracking_line_binding` receipt.
            binding=(apertures=length(_aperture_specs(task.elements)),
                     collision_markers=_collision_marker_count(task.elements)))
end

"""
    TrackingTask(elements; policy=nothing,
                 hooks=(), artifact=nothing, machine=nothing,
                 contracts=..., analyses=...)

Construct a tracking workflow from one element spec or a sequence of element
specs. The sequence is stored as a tuple so it can later compile to the
tuple-based runtime line used by `fusedTrack`. If `policy=nothing`, a default
policy is inferred from the representation passed to `execute!`. An explicit
policy must match storage and its resolved worker count or CUDA launch geometry
is applied to both fused and isolated tracking segments. The immutable
`TrackingContext` used by context-aware stochastic
tracking snapshots the Octopus global RNG state at execution time. `hooks` may
contain scheduled or unscheduled observers and actions.
Actions run before each turn and may mutate the representation; observers run
after each turn and should be read-only.

Line-level hooks can also appear inside `elements`:

```julia
line = (
    crab_cavity,
    beam_beam,
    ScheduledObserver(MomentObserver(; name = "post_bb")),
    radiation,
)
```

Inactive scheduled line hooks do not break fusion. `TrackingTask` caches plans
by active hook pattern; each plan segment holds its runtime element tuple in a
`Ref`, and the general turn loop rebuilds that tuple every turn through the
pure `update_line` hook and stores it back, so turn-dependent elements
(`TurnModulated`) are realised per turn without mutating any runtime object.
A bare task (no hooks, no artifact) takes the fast loop instead, which has no
segment: it rebinds a local to the rebuilt tuple each turn, and that local
dies with the call (`docs/current_runtime.md`), so neither loop persists a
rule's successor across `execute!` calls -- see `execute!`.

Task-level hooks are given through `hooks` alone: the `actions` and `observers`
keywords, its compatibility aliases, were removed in the API cleanup (owner
decision 6, 2026-12-05) and are refused by name with `hooks = (...)` as the
remedy, before anything is built. The task's `actions` and `observers` fields
remain as storage: `hooks` is classified into them.

`elements` may be a [`Lattice`](@ref): the task holds it, the object itself,
in its source-lattice slot (`task.source_lattice`; `nothing` for a tuple, a
vector or a bare line), and `execute!(task)` tracks the beam attached to it
(`lattice.beam`) in place (see `execute!`). The task records the machine its
run artifact embeds and its `ReferenceRamp` check reads: `Machine(lattice)` by
default, or the `machine` option, provenance only (API migration stage 5,
ruling 30): `TrackingTask(machine[:HSR]; machine = machine)` selects the
lattice by name and keeps the machine, its other lattices and its saved data
with the task. The lattice must be one of the machine's by identity; a lattice
it does not hold, or a task built from a tuple, a vector or a bare line, is
refused by name. `TrackingTask(machine)`, the Machine-taking spelling stage 5
retired, was removed in API migration stage 7 (ruling 46): a `Machine` where a
line is expected is refused by name with both replacements.

A `StrongStrongCollision` marker in `elements` -- bare, placed through a
`BeamLine` or inside a line kept whole -- is INERT here (R2 of
`docs/design/machine_description_followups.md`, 2026-11-26): it appends
nothing and changes nothing, so a lattice of record that holds the
strong-strong machine's marker tracks bitwise as the same lattice without it,
and `one_turn_matrix` and `analyze` give the same matrix. No warning; the
`:tracking_line_binding` receipt and `configuration_report(task, rep).binding`
carry `collision_markers`, the count.

`artifact` attaches the task's [`RunArtifact`](@ref) — the one-HDF5-per-task
sink (`docs/design/run_artifact.md`), the same one `StrongStrongTask` takes.
A bare path string is sugar for `RunArtifact(path)`. It carries the
per-strong-beam luminosity channel (`/luminosity/<label>`, read back with
`read(TaskOutput(path), :luminosity)`: the strong-beam element's own `name`,
`<name>[k]` for the k-th of several sharing one, the positional
`strong_beam_<i>` for an element without a usable name, and its centre arc
length as `s`; plan step 9), the `/losses` group, the execution ledger,
and every named probe view (`MomentObserver(; name=...)`,
`CoordinateSnapshotObserver(; name=...)`, `BPMObserver(...; artifact=true)`)
placed in the line or hooks.

# Loss accounting

Every `execute!` reconciles two independent counts of how many particles are
gone (see [`loss_summary`](@ref)) and reports the result, because a diagnostic
nobody fires is not a diagnostic — and the number that matters,
`unattributed`, is one no user thinks to ask for.

- **Nothing lost**: silent. A clean run prints nothing.
- **`artifact` given**: the accounting goes into its `/losses` group, next to
  the per-aperture names, counts and arc positions, and the console stays
  quiet — a run that asked for an artifact should not also chatter. Read it
  back with `read(TaskOutput(path), :losses)`.
- **Otherwise**: a short summary on `stdout`, broken down per collimator.
- **`unattributed != 0`**: warns either way. It means a coordinate went
  non-finite where nothing was collimating, and that should not be reachable
  only by opening a file afterwards.

The reconciliation costs one `O(N)` non-finite reduction per `execute!` call,
not per turn. `loss_report = false` skips that reduction rather than merely
silencing it, so a caller stepping one turn at a time pays nothing — but it
switches off the **detection** along with the printing: no `unattributed`
warning, and no summary written into the artifact. The per-particle loss
records are unaffected.

With a [`PhaseSpaceResetSpec`](@ref), accounting is per trial and
`loss_report=true` is required. [`phase_space_reset_summary`](@ref) returns
bounded totals for the latest execution window and its final or partial trial;
an artifact records `:reset_trials` and `:reset_losses`, instead of permanent
`:losses`. The snapshot survives continuation and explicit turn replay;
[`clear_phase_space_reset!`](@ref) rearms capture without rewinding noise.
"""
function TrackingTask(elements;
                      policy::Union{Nothing,AbstractExecutionPolicy}=nothing,
                      seed=_NOT_GIVEN,       # retired 2026-10-16; throws below, `nothing` included
                      hooks=(),
                      actions=_NOT_GIVEN,    # removed in the API cleanup; throws below, `nothing` included
                      observers=_NOT_GIVEN,  # removed in the API cleanup; throws below, `nothing` included
                      contracts::Vector{DataType}=_collect_contracts(elements),
                      analyses::Vector{DataType}=_collect_analyses(elements),
                      loss_log=_NOT_GIVEN,   # retired 2026-08-18; throws below, `nothing` included
                      loss_report=true,      # a Bool, refused by name otherwise (below)
                      luminosity=_NOT_GIVEN, # retired 2026-08-18; throws below, `nothing` included
                      artifact::Union{Nothing,RunArtifact,AbstractString}=nothing,
                      record_turn_times=false,   # a Bool, refused by name otherwise (below)
                      luminosity_tracking::Symbol=:isolated,
                      machine::Union{Nothing,Machine}=nothing)
    # The compatibility aliases of `hooks` (owner decision 6, 2026-12-05): refused by name, with the
    # call's own hooks written into the remedy, before any other check, warning or object. A removed
    # keyword is refused by its PRESENCE (`_given`, the default `_NOT_GIVEN`), so a given `nothing` is
    # refused too (plan step 5b, the owner's answer 6 of 2026-12-06).
    (_given(actions) || _given(observers)) && throw(_removed_hook_keywords_refusal(actions, observers, hooks))
    loss_report = _require_bool("TrackingTask", :loss_report, loss_report)
    record_turn_times = _require_bool("TrackingTask", :record_turn_times, record_turn_times)
    _given(luminosity) && throw(ArgumentError(
        "TrackingTask: `luminosity`: " *
        "the standalone luminosity outputs were retired (text observer " *
        "2026-08-18; the path keywords 2026-08-17): pass " *
        "artifact=RunArtifact(path; append=..., capacity=...) or " *
        "artifact=path, and read it back with " *
        "read(TaskOutput(path), :luminosity)"))
    _given(loss_log) && throw(ArgumentError(
        "TrackingTask: `loss_log`: " *
        "the standalone loss log was retired (2026-08-18): pass " *
        "artifact=RunArtifact(path) or artifact=path -- the loss accounting " *
        "goes into its /losses group -- and read it back with " *
        "read(TaskOutput(path), :losses)"))
    luminosity_tracking in _LUMINOSITY_TRACKING_ROUTES || throw(ArgumentError(
        "luminosity_tracking must be one of $(_LUMINOSITY_TRACKING_ROUTES); " *
        "got $(repr(luminosity_tracking))"))
    element_tuple = _element_tuple(elements)
    # The provenance (`machine`) is judged before any warning or object: a machine that does not
    # hold the task's lattice, or one given to a task without a lattice, is refused by name.
    provenance = _task_provenance(elements, machine, "TrackingTask")
    # Retired by the 2026-10-16 neighbour audit (lead U3-1): the keyword had
    # warned "deprecated" and then IGNORED the value, a configuration set but
    # not read. The counter RNG is seeded once per process; pass it there.
    _given(seed) && throw(ArgumentError(
        "the TrackingTask seed keyword was retired (it was ignored after a " *
        "deprecation warning): seed the counter RNG with " *
        "set_global_rng!(seed=$(_retired_seed_value(seed))) before constructing the task"))
    _warn_duplicate_radiation_streams(element_tuple)
    _warn_duplicate_particle_tune_streams(element_tuple)
    reported_sharing = _warn_duplicate_turn_modulation_streams(element_tuple)
    action_tuple, observer_tuple = classify_task_hooks(hooks)
    art = artifact === nothing ? nothing :
          artifact isa RunArtifact ? artifact : RunArtifact(String(artifact))
    return TrackingTask(element_tuple, policy, action_tuple, observer_tuple, contracts, analyses,
                        Ref{Int64}(0), Ref{Any}(nothing), Dict{Any,Any}(),
                        loss_report, Ref{Any}(nothing), art, Ref{Any}(WeakRef(nothing)),
                        record_turn_times, Float64[], luminosity_tracking, reported_sharing,
                        Ref{Any}(nothing), Ref{Any}(nothing), Threads.Atomic{Int}(0),
                        provenance, _description_boundaries(elements), Ref{Any}(nothing),
                        _has_accelerating_cavity(element_tuple), _task_source_lattice(elements),
                        Ref{Any}(nothing))
end

"""
    _removed_hook_keywords_refusal(actions, observers, hooks = ()) -> ArgumentError

The refusal of `TrackingTask(...; actions = ..., observers = ...)`, the
compatibility aliases of `hooks` removed in the API cleanup (owner decision 6,
2026-12-05): names the keywords the call gave and writes the replacement,
`hooks = (...)`, with every hook the call gave in it (its own `hooks` first,
then the actions, then the observers, the order the aliases were merged in).
"""
function _removed_hook_keywords_refusal(actions, observers, hooks=())
    # Presence, not value: a keyword given as `nothing` is named too (plan step 5b), and adds no hook.
    given = [string(k) for (k, v) in ((:actions, actions), (:observers, observers)) if _given(v)]
    items = String[]
    # The removed merge's order: the call's own `hooks`, then `actions`, then `observers` (the
    # neighbour review's lead R1-4: the remedy must keep the hooks the call already gave).
    for v in (hooks, actions, observers)
        (_given(v) && v !== nothing) || continue
        append!(items, (string(nameof(typeof(h))) * "(...)" for h in (v isa Union{Tuple,AbstractVector} ? v : (v,))))
    end
    hooks = isempty(items) ? "()" : length(items) == 1 ? "(" * items[1] * ",)" : "(" * join(items, ", ") * ")"
    return ArgumentError(
        "the TrackingTask keyword$(length(given) == 1 ? "" : "s") " *
        join(("`$(k)`" for k in given), " and ") * ", " *
        "$(length(given) == 1 ? "a compatibility alias" : "compatibility aliases") of `hooks`, " *
        "$(length(given) == 1 ? "was" : "were") $(_REMOVED_IN_API_CLEANUP): " *
        "give every task-level action and observer through `hooks`, `TrackingTask(elements; hooks = $(hooks))`")
end

"""
    _retired_seed_value(seed) -> String

The value a retired per-task `seed` keyword's remedy writes into
`set_global_rng!(seed = ...)`: the given seed when it is a non-negative
integer, else a placeholder (a given `nothing` or a String is no seed).
"""
_retired_seed_value(seed) = seed isa Integer && !(seed isa Bool) && seed >= 0 ? string(seed) : "<a non-negative integer>"

"""
Public configuration options of `TrackingTask` itself, the twin of
`strong_strong_task_option_schema()`. Checked by
`validate_configuration_metadata()`: every key must be a field, every declared
default must equal what the constructor builds, and every option must name a
runtime consumer. `artifact` and `loss_report` were accepted as public
keywords with no schema entry, no `configuration_report` entry and no receipt
until the 2026-10-16 fix batch (neighbour audit S4-10, the concrete instance
of the unchecked-converse family): both name the `:tracking_output` receipt,
recorded once per `execute!` after every refusal that can stop the run before
its first turn -- the artifact's prepare, the observers' prepare, the
fused-route refusal (or in its place without an artifact) -- with the
artifact path, the luminosity channels it opened and `loss_report`; the artifact's own options are carried by the
`:run_artifact_output` receipt the prepare records (`?run_artifact_option_schema`).
"""
tracking_task_option_schema() = (
    record_turn_times=ConfigurationOptionMeta(Bool, false,
        "Record complete-turn wall-clock seconds, read back with " *
        "`turn_timings(task)`. OPT-IN because it costs storage without bound " *
        "-- 8 bytes per turn, against workloads that run 1e7 turns -- and " *
        "because on CUDA it synchronizes the device at every complete-turn " *
        "boundary and therefore PERTURBS the throughput it measures; leave it " *
        "off for production timing. PER RANK under MPI: each rank clocks its " *
        "own shard's turn and no collective is issued (a collective belongs at " *
        "a run's entry, not inside a per-turn loop), so a reader takes the MAX " *
        "across ranks -- the slowest rank is the turn's wall time. CLEARED at " *
        "the top of every `execute!`, so index i is turn `first_turn + i - 1` " *
        "for the window just run, which is the only rule that survives a " *
        "repositioned (`start_turn=`) call.";
        category=:diagnostics, consumer=:tracking_turn_timing,
        perturbs_timing=true),
    luminosity_tracking=ConfigurationOptionMeta(Symbol, :isolated,
        "Which route produces each strong beam's luminosity for the run " *
        "artifact: `:isolated` (default) lifts the beam-beam element out of " *
        "the fused traversal into its own plan segment; `:fused` folds the " *
        "luminosity inside the single fused pass. The NUMBER IS THE SAME -- " *
        "bit-identical, because the fused route reuses the isolated route's " *
        "fixed 64-chunk partition and chunk-ordered fold -- so this is an " *
        "execution choice. Measured on the production fixed point, medians of " *
        "three: `:fused` is 1.13x faster at 16 CPU threads and 1.08x at 64. " *
        "CPU ONLY: on CUDA the split costs nothing (measured 0.96x, i.e. " *
        "marginally faster than fusing), so the device keeps `:isolated` and " *
        "asking for `:fused` there is refused rather than silently downgraded.";
        category=:execution, consumer=:tracking_luminosity_route,
        supported_backends=(CPUThreadsBackend,)),
    artifact=ConfigurationOptionMeta(Union{Nothing,RunArtifact}, nothing,
        "The run artifact (docs/design/run_artifact.md): one HDF5 file per task " *
        "carrying the per-strong-beam luminosity channel (/luminosity/<label>: the " *
        "strong-beam element's own name, <name>[k] for the k-th of several sharing one, " *
        "the positional strong_beam_<i> without a usable name; its centre arc length " *
        "stamped as s) on independent turn axes, the /losses group, the per-execution ledger and " *
        "every named probe view; a bare path is constructor sugar, the same sink " *
        "StrongStrongTask takes. Read it back with read(TaskOutput(path), kind; ...). " *
        "The :tracking_output receipt carries the path and the channel labels the " *
        "artifact opened with, as applied (a continued file written with the positional " *
        "labels keeps them); the artifact's own options (append, capacity, " *
        "record_turn_modulation) are carried as resolved by the :run_artifact_output " *
        "receipt its prepare records.";
        category=:output, consumer=:tracking_output),
    loss_report=ConfigurationOptionMeta(Bool, true,
        "Reconcile the two independent loss counts once per execute! (one O(N) " *
        "non-finite reduction, not per turn) and report the result: into the " *
        "artifact's /losses group when one is attached, on stdout otherwise, with " *
        "a warning whenever `unattributed != 0`. `false` skips the reduction, and " *
        "with it the detection: no unattributed warning, no summary in the " *
        "artifact. The per-particle loss records are unaffected. A task with " *
        "PhaseSpaceResetSpec requires true and reconciles every trial before " *
        "restoration; its bounded summary and reset_trials/reset_losses " *
        "artifact products describe trial outcomes.";
        category=:diagnostics, consumer=:tracking_output),
    machine=ConfigurationOptionMeta(Union{Nothing,Machine}, nothing,
        "The machine the task records. Provenance only, never selection (API migration stage 5, ruling 30): " *
        "the lattices are the positional arguments, and each must be one of this machine's lattices by " *
        "identity; a lattice it does not hold, or a task built from a tuple, a vector or a bare line, is refused " *
        "by name. `nothing` (default): the machine derived from the input, Machine(lattice) for a lattice, the " *
        "pair's machine for two lattices, none for tuples and lines. Three readers: the run artifact embeds its " *
        "snapshot (read_machine(out), read(out, :machine)); a ReferenceRamp's run check compares the design " *
        "reference the machine saved for the tracked lattice (data[:design_references][:NAME]); and the " *
        ":beam_references receipt of a line that can move its reference (an accelerating cavity or a " *
        "ReferenceRamp), with or without an artifact, carries that saved design reference as `design`. Inactive " *
        "without an artifact, a ReferenceRamp and an accelerating cavity; it moves no coordinate. The " *
        ":run_artifact_output receipt carries the recorded machine's name as `machine` (nothing without one).";
        category=:output, consumer=:run_artifact_output),
)

"""
    turn_timings(task::TrackingTask) -> Vector{Float64}

Complete-turn wall-clock seconds for the window most recently executed, or an
empty vector when `record_turn_times=false`. A defensive copy.

The `StrongStrongTask` method of this same accessor is in
`src/tasks/strongstrong/interface.jl`; one accessor, one meaning, two tasks.
"""
turn_timings(task::TrackingTask) = copy(task.turn_times)

"""
    _stamp_turn!(record, times, t0, backend) -> nothing

Close one complete-turn boundary. On CUDA the device must be drained before the
clock is read: `_cuda_launch_track_policy!` (`src/track/phase6d_track.jl`)
queues work and returns, so an unsynchronized stamp measures launch-queue
latency rather than the turn. The OPENING boundary is closed by the caller
before its loop -- without it turn 1, and only turn 1, absorbs whatever was
already in flight at entry.
"""
@inline function _stamp_turn!(record::Bool, times::Vector{Float64},
                              t0::UInt64, backend)
    record || return nothing
    backend === CUDABackend && _HAS_CUDA && CUDA.synchronize()
    push!(times, (time_ns() - t0) * 1.0e-9)
    return nothing
end

"""Drain the device so the first turn starts from an empty queue."""
@inline function _open_turn_boundary(record::Bool, backend)
    record && backend === CUDABackend && _HAS_CUDA && CUDA.synchronize()
    return nothing
end

"""
    loss_record(task) -> LossRecord or nothing

The task's loss record, or `nothing` if the line has no aperture or the task has
not run yet. Allocated on the first `execute!`, sized and placed to match the
representation it is given.
"""
loss_record(task::TrackingTask) = task.loss_record[]

loss_summary(rep_or_beam, task::TrackingTask) = loss_summary(rep_or_beam, task.loss_record[])
# Disambiguation, not convenience. `loss_summary(::Phase6DRep, record)` is more
# specific in the first argument and the method above is more specific in the
# second, so neither dominates and the call was a MethodError -- for exactly the
# argument `execute!(task, rep; turns=...)` hands the caller. Passing a `Beam`
# happened to work, because its method is untyped in both positions.
loss_summary(rep::Phase6DRep, task::TrackingTask) = loss_summary(rep, task.loss_record[])

"""
    _effective_spec(entry::LineEntry) -> spec

The spec a placement COMPILES: the entry's spec with its overrides merged on
top, the merge `compile_runtime(entry::LineEntry)` (src/elements/beam_line.jl)
performs through `_merged_params` before compiling, and the entry's own spec
object when it carries no overrides (or is not an `ElementSpec` -- an in-line
observer placed in a line, which compile routes elsewhere). Every spec-level
walk over a line's placements reads THIS, never `getfield(entry, :spec)`: the
four `LineEntry` collectors (`_collect_radiation_ids!`,
`_collect_aperture_specs!`, `_collect_declared!` here,
`_collect_turn_modulation_ids!` in src/elements/turn_modulated.jl) read
the raw spec, so a rule, a radiation stream or an aperture given only through
a placement override was invisible to every pre-tracking walk while the
compiled line carried it -- measured as two
override-only rules sharing `rng_id` 7 with no warning against a receipt of
`rng_ids: [7, 7]` (2026-10-13 neighbour audit, U1-2). Building the merged
spec is cheap (one `Dict` merge) and side-effect free apart from the
unknown-key warning compile itself issues.
"""
function _effective_spec(entry::LineEntry)
    spec = getfield(entry, :spec)
    (isempty(getfield(entry, :overrides)) || !(spec isa ElementSpec)) && return spec
    return ElementSpec{kind(spec)}(_merged_params(entry))
end

"""
Warn when two radiation placements in a line share an RNG stream.

`LumpedRadSpec` auto-assigns a fresh `rng_id` per spec OBJECT, so placing one
spec object twice — repeating a `BeamLine` cell is the natural way — makes
every placement draw the SAME noise for a given (turn, particle):
perfectly correlated kicks, and excitation variance scaling with the square
of the placement count instead of linearly (2026-08-05 audit, F14; measured
two kicks = exactly 2× one). Until line placements carry an identity of
their own (the deferred observer-identity scheme in the archived BPM row,
`docs/history/todo_ledger_archive.md`),
distinct specs — or explicit distinct `rng_id`s — are the remedy, and this
warning is what keeps the trap from being silent.
"""
function _warn_duplicate_radiation_streams(elements::Tuple)
    ids = UInt64[]
    _collect_radiation_ids!(ids, elements)
    length(ids) == length(unique(ids)) && return nothing
    dup = [id for id in unique(ids) if count(==(id), ids) > 1]
    @warn "multiple stochastic radiation placements share an rng_id: their " *
          "excitation draws are identical (correlated kicks; variance grows " *
          "with the square of the placement count, not linearly). Give each " *
          "placement its own LumpedRadSpec or an explicit distinct rng_id." rng_ids = dup
    return nothing
end
_collect_radiation_ids!(ids, elements::Tuple) =
    (foreach(e -> _collect_radiation_ids!(ids, e), elements); ids)
_collect_radiation_ids!(ids, elements::AbstractVector) =
    (foreach(e -> _collect_radiation_ids!(ids, e), elements); ids)
_collect_radiation_ids!(ids, entry::LineEntry) =
    _collect_radiation_ids!(ids, _effective_spec(entry))
function _collect_radiation_ids!(ids, element::ElementSpec{:line})
    foreach(e -> _collect_radiation_ids!(ids, e), line_entries(element))
    return ids
end
_collect_radiation_ids!(ids, element::ElementSpec{:lumped_radiation}) =
    (push!(ids, UInt64(getparam(element, :rng_id, 0))); ids)
_collect_radiation_ids!(ids, element) = ids

"""
    _warn_duplicate_turn_modulation_streams(elements::Tuple) -> ReportedSharing

The turn-modulation sibling of `_warn_duplicate_radiation_streams`: two ELEMENTS
whose stochastic rules (`WhiteNoise`, `PinkNoise`, `SpectralNoise`) share an
`rng_id` draw identical per-turn offsets (the counter RNG keys on
`(seed, turn, rng_id, slot)` and the slot numbering is per element), so their
noise is fully correlated. Each element contributes each of its distinct ids
ONCE (`_collect_turn_modulation_streams!`, src/elements/turn_modulated.jl), so
one id shared by the entries of a single cavity -- independent by slot -- does
not warn, while the same id on two cavities does. Two causes, one warning
each (2026-10-16 neighbour audit, U8-16): one spec OBJECT placed more than
once, whose rules hold one stream at every placement (the natural way is a
repeated `BeamLine` cell), worded as placements with the remedy "a second
spec"; and distinct specs sharing an id, worded as distinct elements with the
remedy "their own rng_id" (and a note when some of them are placements of one
spec). The message said "on different elements" for both until then. Runs
`_warn_duplicate_turn_tables`, the table analogue, first, so every constructor
that checks streams checks tables through the one call it already makes
(`TrackingTask` here; `StrongStrongTask` over both lines in
src/tasks/strongstrong/interface.jl), and returns what both named as a
`ReportedSharing` for the task to keep.
"""
function _warn_duplicate_turn_modulation_streams(elements::Tuple)
    digests = _warn_duplicate_turn_tables(elements)
    streams = _collect_turn_modulation_streams!(Any[], elements)
    ids = UInt64[s.rng_id for s in streams]
    dup = UInt64[id for id in unique(ids) if count(==(id), ids) > 1]
    isempty(dup) && return ReportedSharing(Set{UInt64}(), digests)
    placed, placements, distinct, mixed = _partition_shared(dup, id -> Any[s.spec for s in streams if s.rng_id == id])
    if !isempty(placed)
        @warn "$(_placement_phrase(placements)) share an rng_id through its turn-modulation " *
              "rules: a spec's rules draw from one stream wherever the spec is placed, so slots " *
              "of the same index apply identical per-turn offsets at every placement (fully " *
              "correlated noise; different slot indices stay independent). Place a second spec " *
              "with its own rng_id instead of the same object twice." rng_ids = placed placements = placements
    end
    if !isempty(distinct)
        @warn "multiple turn-modulation rules on distinct elements share an rng_id: slots of " *
              "the same index draw identical values on every element holding it (fully " *
              "correlated noise; different slot indices, and spectral tables of different " *
              "lengths, stay independent). Give each element's rules their own rng_id." *
              (mixed ? " Some of these elements are placements of one spec object." : "") rng_ids = distinct
    end
    return ReportedSharing(Set(dup), digests)
end

# Split the duplicated keys (ids or digests) by cause: `placed` holds the keys
# whose owners (`owners_of(key)`, the spec objects holding the key, one per
# placement visited) are ONE object, with the placement count per key;
# `distinct` the keys held by two or more distinct specs; `mixed` whether any
# of the latter also has one spec placed twice among its owners.
function _partition_shared(dup::Vector{UInt64}, owners_of)
    placed, placements, distinct = UInt64[], Int[], UInt64[]
    mixed = false
    for key in dup
        owners = owners_of(key)
        if all(o -> o === owners[1], owners)
            push!(placed, key)
            push!(placements, length(owners))
        else
            push!(distinct, key)
            length(unique(objectid, owners)) < length(owners) && (mixed = true)
        end
    end
    return placed, placements, distinct, mixed
end
_placement_phrase(placements::Vector{Int}) =
    length(unique(placements)) == 1 ? "$(placements[1]) placements of one element spec" :
    "the placements of one element spec ($(join(placements, ", ")) placements per shared key)"

"""
    _warn_duplicate_turn_tables(elements::Tuple)

The table analogue of `_warn_duplicate_turn_modulation_streams`, run from it
(design `docs/design/spectral_turn_table.md`, D4; owner's go-ahead
2026-10-15): two ELEMENTS whose `TurnTable`s carry equal digests apply
identical per-turn offsets, so their noise is fully correlated -- the shape
`spectral_turn_table` produces when two slots are built with the same
`(seed, rng_id)`, and what two copies of one measured record produce. Each
element contributes each of its distinct digests ONCE (`_collect_turn_tables!`,
src/elements/turn_modulated.jl), so one table on two slots of a single
element -- a deliberate common-mode choice -- does not warn, while equal
digests on two elements do; distinct digests are silent. The message names
the digests and, for each table carrying one, the element kind, the slot
number and the table's name; as for the streams, one spec object placed more
than once is worded as placements and distinct specs as distinct elements,
one warning per cause (U8-16). A `SpectralNoise` has no digest before it
resolves, so this check cannot see a rule beside its offline twin; the
resolved-line check `_warn_resolved_duplicate_tables` below repeats the
comparison on the compiled line once per compilation (2026-10-16), skipping
what was named here. Returns the set of digests named.
"""
function _warn_duplicate_turn_tables(elements::Tuple)
    tables = _collect_turn_tables!(NamedTuple[], elements)
    digests = UInt64[t.digest for t in tables]
    dup = UInt64[d for d in unique(digests) if count(==(d), digests) > 1]
    isempty(dup) && return Set{UInt64}()
    site(t) = "$(t.element) slot $(t.slot): $(repr(t.name)) digest $(repr(t.digest))"
    placed, placements, distinct, mixed = _partition_shared(dup, d -> Any[t.spec for t in tables if t.digest == d])
    if !isempty(placed)
        @warn "$(_placement_phrase(placements)) carry turn-modulation tables of the same digest " *
              "at every placement: the placements apply identical per-turn offsets (fully " *
              "correlated noise). Place a second spec holding its own table instead of the " *
              "same object twice." digests = placed tables = [site(t) for t in tables if t.digest in placed]
    end
    if !isempty(distinct)
        @warn "multiple turn-modulation tables on distinct elements carry the same digest: " *
              "their per-turn offsets are identical (fully correlated noise). Build each " *
              "element's table with its own seed or rng_id, or hand each its own record." *
              (mixed ? " Some of these elements are placements of one spec object." : "") digests = distinct tables = [site(t) for t in tables if t.digest in distinct]
    end
    return Set(dup)
end

"""
    _warn_resolved_seed_drift(lines)

The `execute!`-time companion of the two constructor checks above, run on
EVERY `execute!` of both task kinds after the line compiled and its window
was checked: `lines` is a tuple of `(elems, beam)` pairs, a compiled physics
line with `nothing` (a `TrackingTask`) or its beam number (the two lines of
a `StrongStrongTask`). A `SpectralNoise` resolves to a `TurnTable` under the
global seed in force when the line compiles and the table then stays as
synthesised, while `WhiteNoise` and `PinkNoise` read the seed every turn
(`?SpectralNoise`); before this warning a `set_global_rng!` between two
windows left the receipt's canonical name (`seed=<s>`) as the only evidence
(2026-10-16 neighbour audit, U3-2). One `@warn` per `execute!` while the
current `global_rng_seed()` differs from the seed any resolved table carries
(`TurnTable.resolved_seed`, collected by `_resolved_seed_drift` in
src/elements/turn_modulated.jl), naming each drifted element and slot with
its seed and digest, the global seed, that the series are unchanged, and the
remedy: a table is re-synthesised only when its line recompiles, which a new
task does at its first `execute!` (a knob assignment, an in-place spec change
or, on a line with apertures, a beam of another shape or backend recompiles
too: `_runtime_entries`). Nothing is changed by the warning; the table stays
frozen (owner decision, 2026-10-16).
"""
function _warn_resolved_seed_drift(lines)
    seed = global_rng_seed()
    sites = String[]
    for (elems, beam) in lines
        for d in _resolved_seed_drift(elems, seed)
            push!(sites, _line_site(beam) * "$(d.element) $(d.slot): synthesised under seed $(d.seed), " *
                         "digest $(repr(d.digest))")
        end
    end
    isempty(sites) && return nothing
    @warn "the global RNG seed is $(seed) but $(length(sites)) spectral table(s) of this task's " *
          "compiled line were resolved from SpectralNoise rules under another seed and stay as " *
          "synthesised: a SpectralNoise reads the global seed once, when the line compiles (its " *
          "table's canonical name records that seed), while WhiteNoise and PinkNoise read it every " *
          "turn. The tables' series are unchanged. To re-synthesise them under the current seed " *
          "rebuild the task (a new TrackingTask or StrongStrongTask compiles its line at its first " *
          "execute!) or set the seed before the task's first execute!; a knob assignment or a " *
          "spec-parameter change recompiles the line too (?SpectralNoise)." tables = sites global_seed = seed
    return nothing
end

_line_site(::Nothing) = ""
_line_site(beam::Integer) = "beam $(beam)'s line: "

"""
    _warn_resolved_duplicate_tables(lines)

The equal-digest check over the RESOLVED line, run once per compilation from
the compile-cache fill of both task kinds (`_runtime_entries` here; the fill
that leaves both lines current in `_strong_strong_runtime_blocks`,
src/tasks/strongstrong/interface.jl): `lines` is a tuple of
`(specs, elems, beam)` triples, a task's spec line, its compiled physics line
and `nothing` or the beam number. The constructor's two checks read the SPEC
layer, where a `SpectralNoise` has no digest yet, so a rule and an offline
`spectral_turn_table` of the same seed, rng_id and slot on two elements
compiled to one table with no warning (2026-10-16 neighbour audit, U1-6 /
S3-2 / U3-3 / S5-3). Here every table slot of every modulated element
(`_resolved_table_slots`, resolved spectral tables included) joins one list
across the lines, and each digest carried by two or more DISTINCT modulated
elements warns once, naming every site (element, slot, modulated-element
index as the provenance receipt counts it, the beam's line), the digest and
the remedy: a distinct rng_id or slot, or a record of its own. One table on
two slots of ONE element is the deliberate common-mode choice of D4 and
stays silent, as at construction. The wording tells two placements of one
spec object from two distinct elements: the spec-side owners
(`_modulated_spec_owners`) are paired with the compiled modulated elements
index by index when the two walks agree in length, and the message says so
when they do not. A group the constructor already named -- every site's
spec-level rule is the table whose digest it named, or a stochastic rule
whose `rng_id` it named (`reported`, the task's `ReportedSharing`;
`_site_sharing_reported`) -- is skipped: two placements of one spec, two
offline copies of one table and two `SpectralNoise` rules on one explicit id
warned twice for one cause until the 2026-10-16 neighbour audit (U8-16, fix
B's open point). What the constructor could not see -- a rule beside its
offline twin, a rule added after construction -- still warns here.
"""
function _warn_resolved_duplicate_tables(lines, reported::ReportedSharing=ReportedSharing())
    sites = NamedTuple[]
    for (specs, elems, beam) in lines
        modulated = _resolved_table_slots(elems)
        owners = _modulated_spec_owners(specs)
        aligned = length(owners) == length(modulated)
        for (k, m) in enumerate(modulated), s in m.slots
            owner = aligned ? owners[k] : nothing
            push!(sites, (beam = beam, index = k, element = m.element, slot = s.slot, digest = s.digest,
                          name = s.name, owner = owner, aligned = aligned,
                          counts = (length(owners), length(modulated)),
                          reported = _site_sharing_reported(owner, s.index, s.digest, reported)))
        end
    end
    for digest in unique(s.digest for s in sites)
        group = [s for s in sites if s.digest == digest]
        length(unique((s.beam, s.index) for s in group)) >= 2 || continue
        # Every site covered by a constructor warning: one cause, one warning.
        all(s -> s.reported, group) && continue
        labels = ["$(s.element) $(s.slot) (modulated element $(s.index)" *
                  (s.beam === nothing ? ")" : " of beam $(s.beam)'s line)") for s in group]
        placed = all(s.aligned for s in group) && all(s.owner === group[1].owner for s in group)
        if placed
            @warn "$(length(group)) placements of one element spec hold turn-modulation tables of the " *
                  "same digest $(repr(digest)): $(join(labels, ", ")). A spec's rules resolve to the same " *
                  "table at every placement, so the placements apply identical per-turn offsets (fully " *
                  "correlated noise). Place a second spec with its own rng_id, or hand it its own record, " *
                  "instead of the same object twice." digest = digest slots = labels
        else
            note = if !all(s.aligned for s in group)
                counts = first(s.counts for s in group if !s.aligned)
                " Whether two of them are placements of one spec could not be told: the spec walk " *
                "counted $(counts[1]) modulated spec(s) against $(counts[2]) compiled modulated element(s)."
            elseif length(unique(objectid(s.owner) for s in group)) < length(group)
                " Some of them are placements of one spec."
            else
                ""
            end
            @warn "$(length(group)) slots of the compiled line hold turn-modulation tables of the same " *
                  "digest $(repr(digest)): $(join(labels, ", ")). Their per-turn offsets are identical, so " *
                  "the slots apply fully correlated noise. A SpectralNoise resolves when the line compiles " *
                  "to the spectral_turn_table of (global seed, rng_id, slot), so a rule and an offline " *
                  "table built from the same three numbers are one table. Give each element its own " *
                  "rng_id or slot, or hand each its own record." * note digest = digest slots = labels
        end
    end
    return nothing
end

"""
    _site_sharing_reported(owner, index::Int, digest::UInt64, reported::ReportedSharing) -> Bool

Whether the constructor's sharing warnings already covered a resolved table
slot: the spec-level rule at `index` of the owning spec's `_turn_rule_values`
(the position `_resolved_table_slots` carries beside the slot label) is a
table carrying `digest` when the constructor named that digest, or a
stochastic rule -- a `SpectralNoise` that resolved to this table -- whose
`rng_id` it named. An unknown owner (the spec walk and the compiled walk
disagree in count) or a slot beyond the spec's rules is never covered, so the
resolved check warns.
"""
function _site_sharing_reported(owner, index::Int, digest::UInt64, reported::ReportedSharing)
    owner === nothing && return false
    values = _turn_rule_values(owner)
    index <= length(values) || return false
    rule = values[index]
    hasfield(typeof(rule), :digest) && return rule.digest == digest && digest in reported.digests
    hasfield(typeof(rule), :rng_id) && return rule.rng_id in reported.rng_ids
    return false
end

"""
Aperture specs in the line, in lattice order. Their position **is** their
identity: Octopus element specs carry no id of their own, so `element_id` is the
index of the aperture in the compiled line, assigned here.

A line spec met on the way -- a kept-whole (own-state) line in the task
tuple, a bare `BeamLine` placed inside one, an own-state line inside a parent
-- compiles to ONE `CompositeLine` (`_append_runtime_line!` ->
`compile_runtime(::ElementSpec{:line})`), and the aperture binder descends it
(`_aperture_rebind`), so this walk descends its entries in the same order.
Until 2026-10-18 (U2-5) the collector stopped at a line spec: an aperture
inside one was sized out of the record and its kill surfaced only as
unattributed, which a construction-time warning announced (2026-08-05 audit,
U11-8; widened to the bare placed line by the 2026-10-16 audit, S3-1). The
warning retired with the limitation it announced.
"""
function _aperture_specs(elements::Tuple)
    out = ElementSpec{:aperture}[]
    _collect_aperture_specs!(out, elements)
    return out
end

_collect_aperture_specs!(out, elements::Tuple) =
    (foreach(e -> _collect_aperture_specs!(out, e), elements); out)
# Every container `_append_runtime_line!` walks must be walked here identically,
# and every runtime container `_aperture_rebind` descends must have its spec
# descended here: this collector sizes the loss record's `counts` while
# `_bind_apertures` assigns an id to every runtime aperture, and a container
# seen by one walker and not the other leaves `counts` undersized under an
# unchecked `counts[id] += 1` (audit part 7, T3) -- caught since by the count
# check in `_bind_apertures`, which refuses the line instead.
_collect_aperture_specs!(out, elements::AbstractVector) =
    (foreach(e -> _collect_aperture_specs!(out, e), elements); out)
_collect_aperture_specs!(out, element::ElementSpec{:line}) =
    (foreach(e -> _collect_aperture_specs!(out, e), line_entries(element)); out)
_collect_aperture_specs!(out, element::ElementSpec{:aperture}) = (push!(out, element); out)
_collect_aperture_specs!(out, entry::LineEntry) =
    _collect_aperture_specs!(out, _effective_spec(entry))
_collect_aperture_specs!(out, element) = out

"""
Arc position of each aperture, in the order `_aperture_specs` returns them, so
the two line up entry for entry with `aperture_names` and `aperture_counts`.

`s` is the summed `L` of everything ahead of the aperture: the design arc length
a collimator sits at, which is how MAD-X and elegant report one and what makes a
loss file readable without the script that produced it. Zero-length entries --
markers, thin multipoles, in-line observers, the apertures themselves -- advance
nothing; a compiled runtime object advances by its own length
(`_runtime_arc_length`; plan step 9 part (c)), and a position after one with no
length is NaN, which a recording aperture refuses by name
(`_check_recording_aperture_arcs`).

Two honest limits. A `PatchSpec` carries its path length in `dz` rather than
`L`, so a line containing one reports arc length that omits it; folding `dz` in
would be wrong as often as right, because a patch displaces a frame in a
direction that need not lie along the design orbit. And this is arc length only
-- where a magnet sits in *space* still needs the geometry layer that
`docs/theory/misalignment_and_patch_maps.md` Section 8 asks for.
"""
function _aperture_s_positions(elements)
    out = Tuple{Float64,Float64,Any}[]
    _collect_spec_s!(out, elements, Ref(0.0), Val(:aperture))
    return [p[1] for p in out]
end

# One arc walker for every kind that needs positions along the line — the
# aperture s-positions above and the cavity survey below MUST agree with each
# other and with `s_positions(line)`, so there is exactly one traversal
# (U11-1, and the T3 two-walker lesson). Pushes `(s_entry, placement_length)`
# for each spec of kind `K`, advances by `_placement_length` for everything,
# and DESCENDS a line spec it meets -- a kept-whole (own-state) line in the
# task tuple, a bare line placed inside one, an own-state placement inside a
# parent -- entry by entry: that line compiles to one `CompositeLine` whose
# ops every runtime rebind (`_aperture_rebind`, `_survey_rebind`) descends,
# and the two sides must find the same elements in the same order (2026-10-18,
# U2-5; until then the walker advanced by the line's total length and an
# aperture or cavity inside was unseen on this side, so the aperture had no
# arc position and the cavity was refused by the survey's count check). The
# accumulated arc is unchanged, a line's length being its contents' (U11-1).
# The accumulator's final value is the total arc length of the walked
# elements.
_collect_spec_s!(out, elements::Tuple, s, K::Val) =
    (foreach(e -> _collect_spec_s!(out, e, s, K), elements); out)
Base.@nospecializeinfer function _collect_spec_s!(out, @nospecialize(elements::_LongHostTuple), s, K::Val)
    Base.@noinline
    for i in 1:length(elements)
        _collect_spec_s!(out, getfield(elements, i), s, K)
    end
    return out
end
_collect_spec_s!(out, elements::AbstractVector, s, K::Val) =
    (foreach(e -> _collect_spec_s!(out, e, s, K), elements); out)
_collect_spec_s!(out, element::ElementSpec{:line}, s, K::Val) =
    (foreach(e -> _collect_spec_s!(out, e, s, K), line_entries(element)); out)
# `K` may be one kind or a tuple of kinds; a tuple-matched walk keeps LINE
# ORDER for zero-length elements at the same arc position, where an s-sort of
# two single-kind walks interleaves ties arbitrarily (caught by the cavity
# chain: an accelerating cavity and a ring cavity at one s swapped, and the
# chain read a gain that had not happened yet).
@inline _kind_matches(EK::Symbol, K::Symbol) = EK === K
@inline _kind_matches(EK::Symbol, K::Tuple) = EK in K

function _collect_spec_s!(out, element::ElementSpec{EK}, s, ::Val{K}) where {EK,K}
    # The third slot carries the matched spec/entry itself: the cavity survey
    # needs only lengths, but the accelerating-cavity chain validation reads
    # declared parameters, and a second traversal would be the two-walker
    # divergence T3 exists to forbid.
    _kind_matches(EK, K) && push!(out, (s[], _placement_length(element), element))
    # `_placement_length` so a bare own-state line spec in a task tuple
    # contributes its contents' length, not zero (U11-1).
    s[] += _placement_length(element)
    return out
end
function _collect_spec_s!(out, entry::LineEntry, s, Kv::Val{K}) where {K}
    spec = getfield(entry, :spec)
    if spec isa ElementSpec{:line}
        # A line placement descends like a line (above), through the spec it
        # compiles. `_placement_length` first, for its refusal of an `L`
        # override on the placement (U15-8): this walk honours it exactly as
        # `total_length` does, or the two would disagree again (U15-6).
        _placement_length(entry)
        return _collect_spec_s!(out, _effective_spec(entry), s, Kv)
    end
    # An in-line hook placed through a line (`BeamLine("R", d1,
    # ScheduledObserver(...), d2)` flattens to a `LineEntry` whose spec is the
    # hook) is the hook itself to this walk, as it is to the compile walk
    # (`_append_runtime_line!` routes a non-spec placement to the hook path):
    # forwarded, so the probe arm (src/tasks/BeamObservers.jl) collects its
    # arc position and it advances nothing. Until the 2026-10-18 comprehensive
    # audit (F-75) the placement fell through to the length advance below, the
    # probe arm never saw a hook placed through `BeamLine`, and every probe
    # view of a `BeamLine`-built lattice was written without its `s` (probe
    # map size 0 against 1 for the flat tuple of the same line). Forwarded
    # with the placement's provenance segments since plan step 9 (owner
    # decision 17 (iii)): the probe arm stamps the probe's `path` from them;
    # every other arm ignores them (`_collect_placed_hook_s!` below).
    spec isa AbstractElementSpec || return _collect_placed_hook_s!(out, spec, getfield(entry, :path), s, Kv)
    spec isa ElementSpec &&
        _kind_matches(kind(spec), K) &&
        push!(out, (s[], _placement_length(entry), entry))
    # `_placement_length`, not a raw `:L` read (U11-1).
    s[] += _placement_length(entry)
    return out
end
function _collect_spec_s!(out, element, s, ::Val)
    # Keep the original walker's contract for any AbstractElementSpec that is
    # not the parametric ElementSpec shape: its length still advances the arc.
    element isa AbstractElementSpec && (s[] += _placement_length(element))
    return out
end
# A non-spec placement forwarded from a `LineEntry` with its provenance
# segments (`entry.path`): the bare object to every arm but the probe's, which
# keeps the segments for the probe's `path` (src/tasks/BeamObservers.jl).
_collect_placed_hook_s!(out, hook, path, s, K::Val) = _collect_spec_s!(out, hook, s, K)
# The runtime-object arm: the arc walk's one step over a compiled runtime
# object (plan step 9 part (c), the owner's answer 3 of 2026-12-09). It
# advances by the object's own length (`_runtime_arc_length`,
# src/elements/runtime_arc_length.jl), descending a kept-whole `CompositeLine`
# op by op as the spec arm above descends the line it compiled from, so the
# positions after it are the spec line's to the bit; NaN where the object
# defines no length, so every later position reads unknown (`_runtime_arc_step`).
# The same step under every walk: the aperture positions, the cavity survey and
# the reference chain, whose consumers do arithmetic (an unknown position there
# is refused by name before anything runs, `_refuse_unknown_arc` in
# `_bind_line_entries`), and the stamped walks of the probes, the weak-strong
# channels and the strong-strong collision markers (`:__stamped_arc__`), whose
# consumers stamp no `s` where the position is unknown. Until this batch no
# accessor existed: the stamped walks took every runtime object for unknown
# (plan step 9, review lead R1-4) and the other walks advanced nothing, so a
# compiled 2 m drift ahead of a ThinRFCavitySpec gave it `ds_turn` 3.0 for 5.0
# m and an aperture after one `aperture_s` 0.0 for 2.0 m, silently.
#
# The strong-beam arm (plan step 9, owner decision 17 (ii) and (iv)): a
# compiled strong beam handed to a task as a runtime object -- a bare
# `GaussianStrongBeam`, or a runtime wrapper holding one -- is collected under
# the strong beam's kind, in the order `_collect_strong_beams!` reads it (the
# same walk `_strong_beams_of` takes), at the arc it sits: inside a
# `CompositeLine` at its own position there. The specs are collected by the
# kind arms above. Under `:__unknown_arc__` (`_unknown_arc_objects`) the first
# runtime object with no length is collected, the innermost one, at its entry.
_collect_spec_s!(out, element::AbstractTrackOp, s, K::Val) = (_runtime_arc_walk!(out, element, s, K); out)
function _runtime_arc_walk!(out, op, s, ::Val{K}) where {K}
    if op isa Union{ThinStrongBeam,GaussianStrongBeam}
        _kind_matches(:gaussian_strong_beam, K) && push!(out, (s[], _runtime_arc_step(op), op))
        s[] += _runtime_arc_step(op)
        return out
    elseif op isa Union{MisalignedElement,RefTilted,TurnModulated}
        # A wrapper sits where its element does and is as long; a strong beam
        # inside is collected through `inner` (`_descend_strong_beams!`'s field).
        if _kind_matches(:gaussian_strong_beam, K) || _kind_matches(:__unknown_arc__, K)
            _runtime_arc_walk!(out, op.inner, Ref(s[]), Val(K))
        end
        s[] += _runtime_arc_step(op)
        return out
    elseif op isa CompositeLine
        for o in op.ops
            _runtime_arc_walk!(out, o, s, Val(K))
        end
        return out
    end
    _kind_matches(:__unknown_arc__, K) && _runtime_arc_length(op) === nothing && push!(out, (s[], NaN, op))
    s[] += _runtime_arc_step(op)
    return out
end

"""
    _unknown_arc_objects(elements) -> Vector{Tuple{Float64,Float64,Any}}

The runtime objects in `elements` that define no arc length
(`_runtime_arc_length` is `nothing`), in line order, each the innermost such
object at its entry arc (NaN after an earlier one): found by the one arc walk
under the `:__unknown_arc__` tag. Empty for a line of specs and of Octopus's
own runtime types, every one of which answers.
"""
function _unknown_arc_objects(elements)
    out = Tuple{Float64,Float64,Any}[]
    _collect_spec_s!(out, elements, Ref(0.0), Val(:__unknown_arc__))
    return out
end

# How a refusal names a runtime object with no length: its type, and where the
# walk met it.
_unknown_arc_object_label(found) =
    "the runtime object $(nameof(typeof(found[3]))) " *
    (isnan(found[1]) ? "(after another runtime object of unknown length)" : "at s = $(found[1]) m")

"""
    _refuse_unknown_arc(elements, what::AbstractString, dependent::AbstractString)

Refuse, by name and before anything runs, a line whose position-dependent spec
(`dependent`, already named by the caller: a `ThinRFCavitySpec` whose
slip-corrected kick reads the survey, a recording aperture whose `aperture_s`
the artifact writes) would read an arc position the walk cannot know because
a runtime object with no length (`_runtime_arc_length` is `nothing`) sits ahead
of it (plan step 9 part (c), the owner's answer 3 of 2026-12-09). `what` says
which number would be wrong. The remedy is a working route: the element as its
spec, or its length declared for its type. The stamped walks (probes,
luminosity channels, collision markers) do not refuse: they stamp no `s`.
"""
function _refuse_unknown_arc(elements, what::AbstractString, dependent::AbstractString)
    found = _unknown_arc_objects(elements)
    isempty(found) && error("_refuse_unknown_arc: no runtime object of unknown length in the line; " *
                            "the caller's NaN position has another cause")
    first_found = first(found)
    T = nameof(typeof(first_found[3]))
    throw(ArgumentError(
        "$(_unknown_arc_object_label(first_found)) defines no arc length (no `Octopus._runtime_arc_length` " *
        "method for $(T)), and $(dependent) reads an arc position it makes unknown: $(what) would be wrong. Hand " *
        "the task the element as its spec (compile_runtime compiles it the same), or declare the type's " *
        "length in metres, `Octopus._runtime_arc_length(op::$(T)) = <metres>`."))
end

"""
    _weak_strong_channels(elements, strong_beams, reported=Ref{Any}(nothing)) -> NamedTuple

The luminosity channels of a weak-strong task (plan step 9, owner decision 17
of 2026-12-05, items (ii) and (iv)): one per compiled strong beam of
`strong_beams` (`_strong_beams_of`, line order), each found by the ONE arc walk
the probes use (`_collect_spec_s!` under the strong beam's kind and the
stamped-arc tag, the `AbstractTrackOp` arm above collecting a compiled one) in
the same order -- checked equal, count and kind, so a channel can never take
another element's name or position. Returns

- `labels`: the strong-beam element's own `name` (the spec's, never the kind's
  default path label); the k-th of several channels sharing a name
  `<name>[k]`; the positional `strong_beam_<i>` for an element without a name,
  whose name cannot be an HDF5 group name (empty, `"."`, or containing `/`),
  or whose name has the positional form `strong_beam_<j>` (digits) and is not
  the channel's own positional label: such a name, usable as written, would
  give channel `i` channel `j`'s identity, and a continued file holding the
  positional labels would then carry each element's rows into the other's
  group (plan step 9, review lead R1-1: the names `strong_beam_2` and
  `strong_beam_1` on elements 1 and 2 crossed the two channels at the second
  window). If the labels so built are not unique (a name spelling another
  channel's indexed label, `IP[1]` beside two `IP`), every channel takes its
  positional label, with one warning naming the clash -- on rank 0, once per
  cause and task: `reported` (the task's `reported_channel_clash`) keeps the
  clashing labels already warned about;
- `positional`: the positional labels `strong_beam_<i>`, which a continued file
  holding exactly those keeps (`prepare_run_artifact!`'s `positional_labels`);
- `attrs`: `(s = <centre>,)` per channel, the element's entry arc length plus
  half its placement length, stamped on the channel as `s` (a compiled strong
  beam at its own position, a runtime object ahead advancing by its
  `_runtime_arc_length`; plan step 9 part (c)); `(s = nothing,)` where the walk
  met a runtime object with no length at or before the element (the
  `AbstractTrackOp` arm above), so the channel carries no `s` rather than a
  wrong one.
"""
function _weak_strong_channels(elements, strong_beams, reported::Base.RefValue{Any}=Ref{Any}(nothing))
    found = Tuple{Float64,Float64,Any}[]
    _collect_spec_s!(found, elements, Ref(0.0), Val((:gaussian_strong_beam, :__stamped_arc__)))
    n = length(strong_beams)
    walked = Symbol[_ws_channel_kind(f[3]) for f in found]
    compiled = Symbol[_ws_channel_kind(b) for b in strong_beams]
    walked == compiled || error(
        "the weak-strong luminosity channels: the arc walk over the task's line found the strong " *
        "beams $(walked) and the compiled line holds $(compiled); the two walks disagree, so no " *
        "channel could be given its element's name and position")
    positional = [_ws_positional_label(i) for i in 1:n]
    names = Union{Nothing,String}[_ws_channel_own_name(_ws_channel_name(found[i][3]), positional[i])
                                  for i in 1:n]
    counts = Dict{String,Int}()
    for nm in names
        nm === nothing || (counts[nm] = get(counts, nm, 0) + 1)
    end
    seen = Dict{String,Int}()
    labels = Vector{String}(undef, n)
    for i in 1:n
        nm = names[i]
        if nm === nothing
            labels[i] = positional[i]
        elseif counts[nm] > 1
            k = seen[nm] = get(seen, nm, 0) + 1
            labels[i] = string(nm, "[", k, "]")
        else
            labels[i] = nm
        end
    end
    if !allunique(labels)
        # One cause, one warning, on the rank that writes (review lead R1-6:
        # every rank warned, at every `execute!` of one task).
        if _mp_is_root() && reported[] != labels
            @warn "the weak-strong luminosity channels: the element-name labels $(labels) are not " *
                  "unique (a strong beam's name spells another channel's label); every channel " *
                  "takes its positional label" positional
            reported[] = copy(labels)
        end
        copyto!(labels, positional)
    end
    attrs = NamedTuple[(s=_ws_known_arc(f[1] + f[2] / 2),) for f in found]
    return (labels=labels, positional=positional, attrs=attrs)
end
# The positional label of the i-th channel, `strong_beam_<i>`: the one
# spelling, which the positional-form test below is built from.
const _WS_POSITIONAL_PREFIX = "strong_beam_"
const _WS_POSITIONAL_FORM = Regex("^" * _WS_POSITIONAL_PREFIX * "[0-9]+\$")
_ws_positional_label(i::Integer) = string(_WS_POSITIONAL_PREFIX, i)
# A name of the positional form `strong_beam_<digits>` is the channel's label
# only as its own positional label; any other such name is no label (review
# lead R1-1).
_ws_channel_own_name(::Nothing, own::String) = nothing
_ws_channel_own_name(nm::String, own::String) =
    (nm != own && occursin(_WS_POSITIONAL_FORM, nm)) ? nothing : nm
# An arc position the walk knows, `nothing` where it met a runtime object (NaN).
_ws_known_arc(s::Float64) = isnan(s) ? nothing : s
_ws_channel_kind(entry::LineEntry) = _ws_channel_kind(getfield(entry, :spec))
_ws_channel_kind(::ElementSpec{K}) where {K} = K
_ws_channel_kind(::GaussianStrongBeam) = :gaussian_strong_beam
_ws_channel_kind(::ThinStrongBeam) = :thin_strong_beam
_ws_channel_kind(x) = Symbol(nameof(typeof(x)))
# The element's own name as a channel label, `nothing` when it has none or it
# cannot be an HDF5 group name: a compiled strong beam carries no name.
_ws_channel_name(entry::LineEntry) = _ws_channel_name(getfield(entry, :spec))
function _ws_channel_name(spec::ElementSpec)
    nm = getparam(spec, :name, nothing)
    nm isa AbstractString || return nothing
    (isempty(nm) || nm == "." || occursin('/', nm)) && return nothing
    return String(nm)
end
_ws_channel_name(x) = nothing

"""
Attach the shared record and the lattice-order id to every aperture in the line.

The record depends on the representation -- its size and its backend -- while the
compiled line does not, so this runs at `execute!` rather than at compile time.
Rebuilding the runtime rather than mutating the spec keeps the user's specs
reusable across beams: two tasks over two beams get two records from one spec.
"""
function _attach_loss_record(elem::Aperture{F,M,R,T}, record, id) where {F,M,R,T}
    return Aperture{F,M,typeof(record),T}(
        elem.method, elem.shape, elem.x_limit, elem.y_limit, elem.dx, elem.dy,
        elem.alive, record, Int32(id))
end

_element_tuple(element::AbstractElementSpec) = (_refuse_stored_kernel(element, "a task's elements"); (element,))
# A line hands the task its placements. One carrying state of its own -- a
# misaligned cryostat -- stays whole, because the wrap has to enclose it; a
# hook inside it is refused by name here, at construction (F-81).
function _element_tuple(line::ElementSpec{:line})
    _line_has_own_state(line) || return _task_description_entries(line)
    _refuse_hooks_in_whole_line(line)
    return (line,)
end
# A task's tuple or vector of elements (API migration stage 2): a Lattice or a
# Machine inside it is refused by name (the lattice itself, or its `.line`, is
# the input; coordinator ruling 2), and its holes are omitted before any hook
# slot, aperture id, survey or collision match is assigned (`_omit_nothing`,
# beam_line.jl). A hole-free tuple is returned as itself.
function _element_tuple(elements::Tuple)
    _refuse_record_children(elements, "a task's elements")
    _refuse_stored_kernel_children(elements, "a task's elements")
    return _omit_nothing(elements)
end
function _element_tuple(elements::AbstractVector)
    _refuse_record_children(elements, "a task's elements")
    _refuse_stored_kernel_children(elements, "a task's elements")
    return Tuple(_omit_nothing(elements))
end
# A bare `nothing` is not a sequence (coordinator ruling D1 at stage 2).
_element_tuple(::Nothing) = throw(ArgumentError(
    "a task's elements are `nothing`: no elements; `()` is the empty task (TrackingTask(()), " *
    "StrongStrongTask((), ()))"))
# A lattice hands the task its line (design D15: `Lattice` joins here, one
# site). The record's context -- the reference, the knob roots, the numeric
# type -- was checked at its construction; the task sees exactly the
# placements the bare line gives, so `TrackingTask(lattice)` and
# `TrackingTask(lattice.line)` compile one and the same runtime line.
_element_tuple(lattice::Lattice) = _element_tuple(getfield(lattice, :line))
# A Machine is not a line (API migration stage 7, ruling 46). The retired spellings that handed one in
# -- `TrackingTask(machine)`, and a one-lattice Machine given as a StrongStrongTask line -- are refused
# here by name, the one site every task's line input arrives at, with both replacements. The analysis
# conveniences (`analyze(analysis, machine)`, `one_turn_matrix(machine)`) keep taking a one-lattice
# machine through `_machine_only_lattice`, which the design does not retire.
_element_tuple(machine::Machine) = throw(ArgumentError(
    "a Machine is not a line: $(_machine_holds(machine)). Select the lattice by name and keep the machine as the " *
    "task's provenance, TrackingTask(machine[:NAME]; machine = machine) for one line or " *
    "StrongStrongTask(machine[:A], machine[:B]; machine = machine) for a pair$(_machine_pair_hint(machine)). " *
    "API migration stage 7 removed TrackingTask(machine) and a Machine given as a StrongStrongTask line " *
    "(deprecated spellings since stage 5)"))
# `Machine("NAME") holds N lattice(s) ("A", "B")`, the former refusals' wording, and the concrete pair selection
# a machine's first two lattices give (one lattice twice: two beams in one ring).
function _machine_holds(machine::Machine)
    names = _machine_names(machine)
    "Machine($(repr(getfield(machine, :name)))) holds $(length(names)) lattice$(length(names) == 1 ? "" : "s") " *
        "($(join(map(repr, names), ", ")))"
end
function _machine_pair_hint(machine::Machine)
    names = _machine_names(machine)
    isempty(names) && return ""
    a, b = names[1], names[min(2, end)]
    " (here StrongStrongTask(machine[:$(a)], machine[:$(b)]; machine = machine), or TrackingTask(machine[:$(a)]; machine = machine))"
end

"""
    _task_machine(elements) -> Union{Nothing,Machine}

The machine a `TrackingTask`'s `machine` field records, by the spelling of its
input (design D14): a `Lattice` is the implicit one-lattice machine
`Machine(lattice)`, and a tuple, a vector or a bare line is `nothing`,
since none carries a lattice's context (name, reference, knob roots, numeric
type) for the snapshot to hold. Called after `_element_tuple`, whose refusal
of a `Machine` given as a line (API migration stage 7) comes first.
"""
_task_machine(::Any) = nothing
_task_machine(lattice::Lattice) = Machine(lattice)

"""
    _task_source_lattice(input) -> Union{Nothing,Lattice}

A task's source-lattice slot (API migration stage 5): the `Lattice` the input is, and `nothing` for a
tuple, a vector, a bare line or an element, which carry no default beam (a `Machine` given as a line
is refused by `_element_tuple` before this is read; API migration stage 7).
"""
_task_source_lattice(::Any) = nothing
_task_source_lattice(lattice::Lattice) = lattice

"""
    _task_provenance(input, machine, who) -> Union{Nothing,Machine}

The machine a task records (its `machine` field, read by the artifact's snapshot and the
ReferenceRamp's design-reference check), from the `machine` option (API migration stage 5,
ruling 30): `nothing` derives it from the input as before (`_task_machine`); a `Machine` must hold
the task's source lattice by identity and is recorded as given. Provenance only: the lattice was
selected by the input.
"""
_task_provenance(elements, ::Nothing, who::AbstractString) = _task_machine(elements)
function _task_provenance(elements, machine::Machine, who::AbstractString)
    _check_provenance_slot(_task_source_lattice(elements), machine, who, "")
    return machine
end

"""
    _check_provenance_slot(lattice, machine, who, slot) -> nothing

Refuse, by name, a provenance machine that does not describe a task's slot: a slot without a
lattice (a task built from a tuple, a vector or a bare line), or a lattice that is not one of the
machine's lattices by identity (`===`; an equal copy is another lattice).
"""
function _check_provenance_slot(lattice, machine::Machine, who::AbstractString, slot::AbstractString)
    mname = repr(getfield(machine, :name))
    lattice === nothing && throw(ArgumentError(
        "$(who)(...; machine = Machine($(mname))): the task$(slot) was built from a tuple, a vector or a " *
        "bare line, which has no lattice for the machine to describe; build it from the machine's lattice, " *
        "$(who)(machine[:NAME]; machine = machine), or omit `machine`"))
    any(l -> l === lattice, getfield(machine, :lattices)) || throw(ArgumentError(
        "$(who)(...; machine = Machine($(mname))): lattice $(repr(_lattice_name(lattice)))$(slot) is not one " *
        "of the machine's lattices ($(join(map(repr, _machine_names(machine)), ", "))) by identity (an equal " *
        "copy is another lattice); select it from the machine, machine[:$(_lattice_name(lattice))], or omit `machine`"))
    return nothing
end

"""
    _refuse_hooks_in_whole_line(line::ElementSpec{:line})

Refuse, by name, an in-line hook inside a line that compiles WHOLE. A line
placed bare as a task's `elements` dissolves into its placements
(`_element_tuple`), where the compile walk's hook path
(`_line_entry_or_nothing`, src/tasks/BeamObservers.jl) picks up a
`ScheduledObserver` or `ScheduledAction` child and gives it a segment of its
own to run in. A line carrying state of its own (a misaligned cryostat, kept
whole so the wrap encloses it), or any line placed inside a tuple, a vector or
another line, compiles through `compile_runtime(::ElementSpec{:line})` to ONE
`CompositeLine`: no segment boundary inside it for a hook to run at, and no
`compile_runtime` method for a hook, so the first `execute!` died with a raw
`MethodError: no method matching compile_runtime(::ScheduledObserver{...})`
that named neither the limitation nor the remedy (2026-10-18 comprehensive
audit, F-81 and F-240; the design's "no in-line hooks inside a composite
assembly", docs/theory/beam_line_composition.md). Called where a line
compiles whole -- `_append_runtime_line!`, for a bare line spec and for a
placement whose spec is a line, on both task kinds' compile -- and by
`_element_tuple` for the bare own-state line, which is therefore refused at
construction. Descends nested lines. What counts as a hook is the compile
walk's own test, so the two cannot disagree.
"""
function _refuse_hooks_in_whole_line(line::ElementSpec{:line})
    hooks = String[]
    _collect_whole_line_hooks!(hooks, line)
    isempty(hooks) && return nothing
    own = [k for k in keys(getfield(line, :params)) if !(k in _SPEC_LABEL_KEYS) && k !== :entries]
    why = isempty(own) ? "it is placed inside a tuple, a vector or another line" :
          "it carries parameters of its own ($(join(sort!(string.(own)), ", ")))"
    throw(ArgumentError(
        "the line $(repr(line_name(line))) compiles whole -- $(why) -- and holds " *
        "$(length(hooks)) in-line hook(s): $(join(hooks, "; ")). A line that compiles to one " *
        "CompositeLine has no segment boundary for a hook to run at; an in-line hook runs " *
        "between the placements of a line that dissolves into the task's elements. Pass the " *
        "line bare as the task's elements with no parameters of its own, place the hook beside " *
        "the line in the task tuple or among the task's hooks, or split the line around it."))
end

function _collect_whole_line_hooks!(out, line::ElementSpec{:line})
    for entry in line_entries(line)
        spec = getfield(entry, :spec)
        if spec isa ElementSpec{:line}
            _collect_whole_line_hooks!(out, spec)
        elseif !(spec isa AbstractElementSpec) && _line_entry_or_nothing(spec, Ref(0)) !== nothing
            push!(out, _hook_description(spec) * " at " * entry_path(entry))
        end
    end
    return out
end

# `ScheduledObserver(MomentObserver)` for a scheduled wrapper (the wrapper's
# hook field per `_HOOK_KINDS`), the bare type name for an unwrapped hook.
function _hook_description(hook)
    for k in _HOOK_KINDS
        hasfield(typeof(hook), k.field) &&
            return "$(nameof(typeof(hook)))($(nameof(typeof(getfield(hook, k.field)))))"
    end
    return string(nameof(typeof(hook)))
end


# Contracts and analyses walk the same containers the runtime line walk does:
# a placement contributes its spec's declarations, and a nested vector or line
# is seen through rather than skipped. Before part 7's T5 fix, a task built
# from a `BeamLine` declared no contracts and no analyses, because a
# `LineEntry` is not an `AbstractElementSpec` and the walk tested only that.
function _collect_contracts(elements)
    contracts = DataType[]
    _collect_declared!(contracts, _element_tuple(elements), required_contracts)
    return unique(contracts)
end

function _collect_analyses(elements)
    analyses = DataType[]
    _collect_declared!(analyses, _element_tuple(elements), supported_analyses)
    return unique(analyses)
end

_collect_declared!(out, elements::Union{Tuple,AbstractVector}, getter) =
    (foreach(e -> _collect_declared!(out, e, getter), elements); out)
_collect_declared!(out, entry::LineEntry, getter) =
    _collect_declared!(out, _effective_spec(entry), getter)
# A line kept whole (one carrying state of its own) still tracks through its
# placements, so their declarations apply to the task.
_collect_declared!(out, line::ElementSpec{:line}, getter) =
    (append!(out, getter(line)); _collect_declared!(out, line_entries(line), getter))
_collect_declared!(out, element::AbstractElementSpec, getter) =
    (append!(out, getter(element)); out)
_collect_declared!(out, element, getter) = out

"""
    _turn_modulation_entries(elems, beam::Int) -> Vector{Any}

The `:turn_modulation` receipt entries of one compiled line: the
`_turn_modulation_provenance!` walk's `(element, slots)` entries with the
task's `beam` attached -- 1 for a `TrackingTask` line, 1 or 2 for the two
lines of a `StrongStrongTask` -- so the receipt and the run artifact's
`/turn_modulation` group say which line a modulated element sat in.
"""
_turn_modulation_entries(elems, beam::Int) =
    Any[(element = e.element, beam = beam, slots = e.slots)
        for e in _turn_modulation_provenance!(Any[], elems)]

"""
    execute!(task::TrackingTask; turns=1, start_turn=nothing)
    execute!(task::TrackingTask, nothing; turns=1, start_turn=nothing)
    execute!(task::TrackingTask, beam::Beam; turns=1, start_turn=nothing)
    execute!(task::TrackingTask, rep; turns=1, start_turn=nothing)

Which beam a call tracks (API migration stage 5, the design's execution table):

| Tracking execution | Resolved beam |
|---|---|
| `execute!(task)` or `execute!(task, nothing)` | Source lattice's attached beam. |
| `execute!(task, new_beam)` | `new_beam`. |

The default is the attached beam (`lattice.beam`) of the `Lattice` the task was built from, read
once at the call's entry and tracked in place (no copy, no reset): repeated calls keep mutating it,
and an explicit beam overrides it for one call without touching the attachment. A task built from
a tuple, a vector or a bare line has no default, and a lattice with `beam === nothing` gives none:
both are refused by name before anything moves. A representation (`rep`) is the coordinate-only
route, with no Beam context. Every route is admitted once per call by the process-wide storage
table: an `execute!` whose coordinates (an array, or the buffer a view, reshape or reinterpretation
of one reads) another `execute!` in progress is tracking is refused by name, before anything moves,
whichever tasks the two are (a lattice's attached beam is shared by every task built on that
lattice), and the table is released on every exit, refusal and failure included. Replacing a
lattice's attachment while a call that resolved it runs is refused too. Under a multi-process
policy these refusals are local and precede the policy's activation; every rank builds the same
beams and attachments, so every rank refuses alike. Replacing the default between calls keeps the
task's absolute turn: the next call continues the program where the task stands (`start_turn`
repositions it explicitly), and the new beam is validated against that position as any beam is.

Execute a tracking task on an existing phase-space representation. Each element
spec in `task.elements` is compiled with `compile_runtime`, one execution
policy is resolved and checked against representation storage, and particles
are tracked through the resulting runtime element sequence in place.

Successful calls continue from the task's next absolute turn, so splitting a
run across multiple `execute!` calls preserves schedules, counter-based random
streams and the turn-dependent updates of the shipped turn-modulation rules.
The last holds because every shipped rule is a pure function of the
`TrackingContext`: `realize` returns the rule itself as its successor, which
the suite's stateless-rule tripwire pins for every rule of the derived
catalogue. A rule's SUCCESSOR is kept only within one call on the fast loop
(a bare task) and within one plan on the general loop (a plan-key flip
restarts from the compiled elements), so a stateful rule, which design D6
admits (`docs/design/turn_modulation.md`), would make split calls differ from
one call until the owner decides to persist successors or forbid state
(2026-10-13 neighbour audit, U1-1). Set `start_turn` to a non-negative
integer to explicitly reposition the task before that call, for example when
restoring a checkpoint. A failed call does not advance the stored turn,
whatever failed: a turn, a finalizer after the last turn, or the output tail
that follows (the loss accounting and the artifact's close); the turn is
stored only once the call has completed in full, and an artifact a failure
leaves open is closed, its lock released, before the error propagates
(2026-10-18 comprehensive audit, F-77).

A task cannot execute concurrently or recursively: its compilation caches,
particle bindings and loss/output state have one owner. Construct independent
tasks for parallel runs. Explicit particle-tune and reset clears acquire the
same guard and refuse while execution is in progress.

Returns `rep`.
"""
execute!(task::TrackingTask, beam::Beam; turns::Integer=1, start_turn=nothing) =
    (Base.ScopedValues.with(_STRONG_BEAM_FACTORS => _strong_beam_factors(beam),
                            _REFERENCE_CONTEXT => beam.reference,
                            _EXECUTING_BEAMS => (beam,)) do
         execute!(task, beam.rep; turns=turns, start_turn=start_turn)
         # The window completed (its turn stored): the beam's current reference follows the executor's
         # transition (ruling 38), the one place it moves.
         _transition_after_window!(task, beam)
     end; beam)
# The method above is the one place a TrackingTask receives the Beam it tracks, the default route's
# resolved beam and an explicit one alike (ruling 35). It puts the beam's factors, its reference and the
# beam itself in scope for the line's compile and the artifact: the physical-input cavities compile
# against the executing beam's reference (`_REFERENCE_CONTEXT`, API migration stage 6, ruling 42), the
# `/beam_references` rows read `_EXECUTING_BEAMS`.

"""
    _window_exit_reference(task::TrackingTask, beam::Beam, next_turn) -> ReferenceParticle{Float64} or nothing

The reference a completed window leaves the beam's coordinates normalized to
(API migration stage 6, ruling 38), or `nothing` when the window moved nothing:
under a `ReferenceRamp` the program's reference for `next_turn` (the knob's
value in the reference's own key, the record built as the knob-built
reference's derivation evaluates it, so a cavity prepared from it is the
knob-built cavity bit for bit); after the single pass of an accelerating line
the chain's exit reference (the last accelerating cavity's exit gamma from the
compiled values in `Float64`, as the chain validator derives it, times the
beam's rest energy); a coordinate-only beam, or a task that has not compiled,
moves nothing.
"""
function _window_exit_reference(task::TrackingTask, beam::Beam, next_turn::Integer)
    current = beam.reference
    current === nothing && return nothing
    cached = task.runtime_entries_cache[]
    cached === nothing && return nothing
    entries = cached[1]
    ramp = _reference_ramp_of(entries)
    ramp === nothing || return _ramp_reference_at(ramp, next_turn)
    task.has_accelerating_cavity || return nothing
    return _accelerating_exit_reference(entries, current)
end

"""
    _accelerating_exit_reference(entries_or_ops, current) -> ReferenceParticle{Float64} or nothing

The exit reference of a line's accelerating chain for a beam whose current
reference is `current`: the last accelerating cavity's exit gamma, derived in
`Float64` from the compiled entry values (`_accelerating_exit_pair`, the chain
validator's arithmetic), times the beam's `mc2`; `nothing` without an
accelerating cavity. Walks compiled entries or a tuple of ops through the
wrappers (`_collect_compiled_cavities!`).
"""
function _accelerating_exit_reference(entries::Tuple, current::ReferenceParticle{Float64})
    compiled = Any[]
    _foreach_unrolled(entry -> _collect_compiled_cavities!(compiled, entry), entries)
    gamma = nothing
    for op in compiled
        op isa ThinAcceleratingCavity || continue
        _, g1 = _accelerating_exit_pair(Float64(op.strength), Float64(op.phase), Float64(op.beta0), Float64(op.gamma0))
        gamma = g1
    end
    gamma === nothing && return nothing
    return ReferenceParticle(; charge=current.charge, mc2=current.mc2, E0=gamma * current.mc2)
end

# The transition after a completed window (ruling 38): the window's exit reference, applied when it names
# other physics than the beam's current reference (`_same_reference`: a flat program's boundary or an
# unmoved reference keeps the beam's own object).
function _transition_after_window!(task::TrackingTask, beam::Beam)
    target = _window_exit_reference(task, beam, task.next_turn[])
    (target === nothing || _same_reference(beam.reference, target)) && return nothing
    _transition_reference!(beam, target)
    return nothing
end

# The executing beam of slot `which` (`_EXECUTING_BEAMS`), or `nothing` under a bare representation.
function _executing_beam(which::Integer)
    beams = _EXECUTING_BEAMS[]
    (beams === nothing || which > length(beams)) && return nothing
    return beams[which]
end

# The source of a window's reference motion for the `/beam_references` row and the receipt: a
# `ReferenceRamp` ("ramp"), an accelerating line ("accelerating"), else the fixed reference ("beam").
_reference_source(task::TrackingTask, ramp) =
    ramp !== nothing ? :ramp : task.has_accelerating_cavity ? :accelerating : :beam

"""
    _saved_design_reference(machine, lattice) -> ReferenceParticle or nothing

The design reference a machine saves for a lattice (`data[:design_references]`,
the entry under the lattice's name, or a bare reference that applies to every
lattice; amendments 26 and 27 of the API migration design note), for the
`/beam_references` row's `design` columns; `nothing` without a machine, a
lattice, or an entry.
"""
function _saved_design_reference(machine, lattice)
    (machine === nothing || lattice === nothing) && return nothing
    data = machine.data
    haskey(data, :design_references) || return nothing
    saved = data[:design_references]
    saved isa ReferenceParticle && return saved
    saved isa Union{AbstractDict,NamedTuple} || return nothing
    name = _lattice_name(lattice)
    for (key, ref) in pairs(saved)
        string(key) == name && ref isa ReferenceParticle && return ref
    end
    return nothing
end

# One `/beam_references` row for beam `which` of an execute! (ruling 41): the window-start references and
# the design reference; `current = initial` until the success path completes the row.
function _beam_reference_row(beam, which::Integer, source::Symbol, design)
    initial = beam === nothing ? nothing : beam.reference
    return (beam=which, source=initial === nothing ? "none" : String(source), design=design,
            initial=initial, current=initial, construction=beam === nothing ? nothing : beam.construction_reference)
end

# The success path's outcome of a TrackingTask window: the row completed with the exit reference and the
# receipt recorded when the reference can move.
function _record_beam_reference_outcome!(task::TrackingTask, runtime_entries, policy, next_turn::Integer)
    beam = _executing_beam(1)
    ramp = _reference_ramp_of(runtime_entries)
    current = beam === nothing ? nothing : beam.reference
    moved = beam === nothing ? nothing : _window_exit_reference(task, beam, next_turn)
    exit = moved === nothing ? current : moved
    art = task.artifact
    art === nothing || _ra_complete_beam_references!(art, [(1, exit)])
    (ramp !== nothing || task.has_accelerating_cavity) || return nothing
    design = _saved_design_reference(task.machine, task.source_lattice)
    _record_execution!(:beam_references, backend_type(policy),
        (slot=art === nothing ? 0 : art.execution_slot, beam=1,
         source=current === nothing ? :none : _reference_source(task, ramp),
         design=_ra_reference_receipt(design), initial=_ra_reference_receipt(current),
         current=_ra_reference_receipt(exit),
         construction=_ra_reference_receipt(beam === nothing ? nothing : beam.construction_reference)))
    return nothing
end

execute!(task::TrackingTask; turns::Integer=1, start_turn=nothing) =
    execute!(task, nothing; turns=turns, start_turn=start_turn)

# The default route: the source lattice's attachment, resolved by the one helper the report shares
# (`_with_default_beam`), then the Beam method above. The resolved value is typed
# `Union{Nothing,Beam}`; the call below is one dynamic dispatch per execute!, below which every
# method is the one an explicit call with a concrete Beam compiles.
execute!(task::TrackingTask, ::Nothing; turns::Integer=1, start_turn=nothing) =
    _with_default_beam(task) do beam
        execute!(task, beam; turns=turns, start_turn=start_turn)
    end

"""
    _with_default_beam(f, task::TrackingTask) -> f(beam)

The one resolution of a `TrackingTask`'s default beam (API migration stage 5,
the execution table; owner decision 9b, 2026-12-05), shared by
`execute!(task)` and `configuration_report(task)`: the attached beam
(`lattice.beam`) of the lattice the task was built from, counted in flight
while `f` runs (a replacement is refused meanwhile, `_lattice_resolve!`) and
released on every exit. A task built from a tuple, a vector or a bare line has
no default, and a lattice with nothing attached gives none: both are refused
by name, with one text for both callers, before `f` runs.
"""
function _with_default_beam(f::F, task::TrackingTask) where {F}
    lattice = task.source_lattice
    lattice === nothing && throw(ArgumentError(
        "this TrackingTask was built from a tuple, a vector or a bare line, so it has no lattice and no " *
        "default beam for execute!(task) or configuration_report(task); pass the beam, execute!(task, beam) " *
        "or configuration_report(task, beam)"))
    beam = _lattice_resolve!(lattice)
    try
        beam === nothing && throw(ArgumentError(
            "lattice $(repr(_lattice_name(lattice))) has no attached beam, the default of execute!(task) and " *
            "configuration_report(task); attach one, lattice.beam = beam, or pass it, execute!(task, beam) or " *
            "configuration_report(task, beam)"))
        return f(beam)
    finally
        _lattice_release!(lattice)
    end
end

"""
    _strong_beam_factors(beam::Beam) -> NamedTuple

The tracked beam's factors of the strong beams' derived scales (design
docs/design/strong_beam_element.md, S8), which `execute!(task, beam)` puts in
scope (`_STRONG_BEAM_FACTORS`) for the line's compile: the weak beam's
`charge`, `r0`, `mc2`, `E0` and `npart` as Float64 (`Float64(T(x))`, the
coordinate type's values), whether `npart` was given and the beam's reference
spelling (the R5 refusals: `:reference` refuses a defaulted `npart`, `:flat`
warns), `n_macro`, the
WHOLE beam's macroparticle count (`Beam.n_global`, every rank's under a
multi-process policy), and the backend type. A small immutable named tuple
of plain values, not an isbits one (`reference_spelling` is a `Symbol` and
`backend` a type, so `isbits` is `false`, measured by the stage-4 review's
phase 2), which the compile cache compares with `isequal`.
"""
function _strong_beam_factors(beam::Beam{BTAG}) where {BTAG}
    p = _beam_scalars(beam)
    # `E0_current` (API migration stage 6, ruling 38): the beam's CURRENT reference energy, in the
    # coordinate type as every factor, beside the construction energy `E0` the scales read; equal until
    # the executor moves the reference. Left out of the compile key (`_scale_factor_key`).
    current = beam.reference
    T = eltype(beam.rep.x)
    return (charge=Float64(p.charge), r0=Float64(p.r0), mc2=Float64(p.mc2),
            E0=Float64(p.E0), npart=Float64(p.npart), npart_given=beam.npart_given,
            reference_spelling=beam.reference_spelling, n_macro=beam.n_global, backend=BTAG,
            E0_current=current === nothing ? Float64(p.E0) : Float64(T(current.E0)))
end
# The factors a compiled line is keyed on: everything the strong beams' derived scales read, which leaves
# out `E0_current` (a moved reference alone recompiles nothing; the scales keep the construction energy).
_scale_factor_key(f) = f === nothing ? nothing : Base.structdiff(f, NamedTuple{(:E0_current,)})

"""
    _EXECUTING_BEAMS

The `Beam` objects an `execute!` is tracking, in slot order (one for a
`TrackingTask`, two for a `StrongStrongTask`), or `nothing` outside an
execution or under a bare representation: put in scope by the two places the
executors receive their resolved beams (ruling 35), read by the run artifact's
`/beam_references` rows and the `:beam_references` receipt (API migration stage
6, ruling 41). The executor's reference transition itself acts on the objects
directly, where it has them.
"""
const _EXECUTING_BEAMS = Base.ScopedValues.ScopedValue{Any}(nothing)

function execute!(task::TrackingTask, rep; turns::Integer=1, start_turn=nothing)
    _begin_tracking_task_mutation!(task,
        "a TrackingTask cannot execute concurrently or recursively; use independent tasks for parallel runs")
    admission = nothing
    try
        admission = _admit_storage!((rep,))
        return _execute_tracking_with_cleanup!(task, rep; turns=turns, start_turn=start_turn)
    finally
        _release_storage!(admission)
        _end_tracking_task_mutation!(task)
    end
end

# ---------------------------------------------------------------------------
# The storage admission (API migration stage 5, ruling 32): the coordinate storage every
# in-flight `execute!` tracks, behind the one admission lock (`_ADMISSION_LOCK`,
# src/lattice/Lattice.jl). A storage identity is `Base.dataids` of an array's root (`parent`
# unwrapped to a fixed point), so a view, a reshape or a reinterpretation shares its buffer's
# identity, an equal copy has its own, and a view's index vector (read, never written) is not
# counted. Every route of both task kinds is admitted once per call and released in the same
# `finally` as the per-task guard; a refused admission inserts nothing and so releases nothing of
# the holder. The table holds in-flight calls only: bounded by construction.
# ---------------------------------------------------------------------------
const _ADMITTED_STORAGE = Dict{UInt,Int}()          # storage identity => admission token
const _ADMISSION_TOKEN = Threads.Atomic{Int}(0)
_storage_root(a) = (p = parent(a); p === a ? a : _storage_root(p))
_storage_ids(a::AbstractArray) = _root_storage_ids(_storage_root(a))
_root_storage_ids(root) = Base.dataids(root)
if _HAS_CUDA
    # CUDA.jl derives a contiguous view or a reshape of a CuArray as a CuArray at a byte `offset` into the same
    # allocation (no `parent`), and its `Base.dataids` is that offset pointer: the allocation's base address,
    # the pointer less the offset, is the storage both share.
    _root_storage_ids(root::CUDA.CuArray) = (UInt(pointer(root)) - UInt(root.offset),)
end
_coordinate_storage_ids(rep::Phase6DRep) = map(_storage_ids, coordinate_arrays(rep))
_coordinate_storage_ids(rep) = ()     # not a representation: the existing refusals answer it
function _admit_storage!(reps::Tuple)
    ids = UInt[id for rep in reps for set in _coordinate_storage_ids(rep) for id in set]
    isempty(ids) && return nothing
    token = Threads.atomic_add!(_ADMISSION_TOKEN, 1) + 1
    lock(_ADMISSION_LOCK) do
        any(id -> haskey(_ADMITTED_STORAGE, id), ids) && throw(ArgumentError(
            "execute!: this beam's coordinate storage is being tracked by another execute! in progress (a " *
            "lattice's attached beam is shared by every task built on that lattice, and one beam handed to two " *
            "tasks is one beam); run them one after the other, or give each its own beam"))
        for id in ids
            _ADMITTED_STORAGE[id] = token
        end
    end
    return (token, ids)
end
_release_storage!(::Nothing) = nothing
function _release_storage!(admission::Tuple{Int,Vector{UInt}})
    token, ids = admission
    lock(_ADMISSION_LOCK) do
        for id in ids
            get(_ADMITTED_STORAGE, id, 0) == token && delete!(_ADMITTED_STORAGE, id)
        end
    end
    return nothing
end
# Which coordinates of two representations share storage, by name, for the pair refusal.
function _shared_coordinates(rep1, rep2)
    names = (:x, :px, :y, :py, :z, :pz)
    ids1, ids2 = _coordinate_storage_ids(rep1), _coordinate_storage_ids(rep2)
    return [(names[i], names[j]) for i in eachindex(ids1) for j in eachindex(ids2)
            if !isdisjoint(ids1[i], ids2[j])]
end

function _begin_tracking_task_mutation!(task, message)
    Threads.atomic_cas!(task.execution_guard, 0, 1) == 0 || throw(ArgumentError(message))
    return nothing
end
_end_tracking_task_mutation!(task) = (task.execution_guard[] = 0; nothing)

function _execute_tracking_with_cleanup!(task, rep; turns::Integer=1, start_turn=nothing)
    # Refuse a nested call before compilation and, crucially, outside the
    # failure cleanup below: that cleanup belongs to the outer pending trial.
    existing_reset_state = task.phase_space_reset[]
    existing_reset_state !== nothing && existing_reset_state.running && throw(ArgumentError(
        "a PhaseSpaceReset task cannot execute concurrently or recursively"))
    existing_tune_state = task.particle_tunes[]
    existing_tune_state !== nothing && existing_tune_state.running && throw(ArgumentError(
        "a particle-tune task cannot execute concurrently or recursively"))
    previous_record, previous_owner = task.loss_record[], task.loss_owner[]
    previous_runtime_entries = task.runtime_entries_cache[]
    previous_admission = existing_reset_state === nothing ? 0 : existing_reset_state.admission
    previous_tune_admission = existing_tune_state === nothing ? 0 : existing_tune_state.admission
    try
        return _execute_tracking_window!(task, rep; turns=turns, start_turn=start_turn)
    catch
        state = task.phase_space_reset[]
        tune_state = task.particle_tunes[]
        if (state !== nothing && state.admission == previous_admission) ||
           (tune_state !== nothing && tune_state.admission == previous_tune_admission)
            # Compilation can allocate a candidate beam's loss scratch before
            # ownership or artifact validation refuses it. An unadmitted call
            # must preserve the last accepted trial's public loss diagnostics.
            task.loss_record[] = previous_record
            task.loss_owner[] = previous_owner
            # Keep accepted resolved noise tables, even if the global seed
            # changed meanwhile. Their cache key still detects real spec or
            # knob changes; rejected windows must not resynthesise them.
            task.runtime_entries_cache[] = previous_runtime_entries
            empty!(task.plan_cache)
        end
        rethrow()
    end
end

function _execute_tracking_window!(task::TrackingTask, rep; turns::Integer=1, start_turn=nothing)
    nturns, first_turn, next_turn =
        _task_execution_window(task.next_turn[], turns, start_turn)
    if (nturns > 1 || first_turn != 0) && task.has_accelerating_cavity
        throw(ArgumentError(
            "this line contains an accelerating cavity and the requested " *
            "window (turns = $(nturns), starting at turn $(first_turn)) " *
            "re-traverses it: the second pass would track against a stale " *
            "reference energy, silently. An accelerating line is " *
            "SINGLE-PASS -- execute exactly one turn from turn 0, or unroll " *
            "multipass recirculation per " *
            "docs/design/survey_and_reference_channel.md."))
    end
    runtime_entries = _runtime_entries(task, rep)
    runtime_elems = _physics_line(runtime_entries)
    # A turn table that cannot serve this window throws HERE, before any turn
    # runs and before the stored turn advances (src/elements/turn_modulated.jl).
    _check_turn_window(runtime_elems, first_turn, nturns)
    # A spectral table resolved at compile keeps the seed it was synthesised
    # under; while the global seed differs, every execute! says so by name
    # (`TurnTable.resolved_seed`; 2026-10-16 neighbour audit, U3-2).
    _warn_resolved_seed_drift(((runtime_elems, nothing),))
    resolved_policy = _resolve_execution_policy(task.policy, rep)
    # The explicit CUDA cuts (`SegmentCuts`, `SubLines`; docs/design/gpu_line_segments.md, D5, D6, D7),
    # resolved against the task's placements before anything runs, refused by name here when they cannot be
    # honoured; the plan builder applies them and the launch sees the size rule `:auto` on each piece.
    # One assignment each: later closures capture both (a reassigned capture grows a Core.Box).
    explicit_cuts = resolved_policy isa ResolvedCUDAExecutionPolicy && _explicit_segments(resolved_policy.segments)
    segment_plan = explicit_cuts ? _resolve_task_segment_cuts(task, resolved_policy, runtime_elems, rep) :
                                   _NO_TASK_SEGMENT_CUTS
    policy = explicit_cuts ? _with_segments(resolved_policy, :auto) : resolved_policy
    # Activated ONCE per call. Activation is what opens the communicator and
    # records the receipt naming it, so a second activation would record a
    # second receipt for one run; the scope is then entered twice, around the
    # tracking and around the accounting that follows it.
    active = _activate_resolved_policy!(policy)
    # CLEARED per call, never appended. `execute!` accepts `start_turn=`, so an
    # appended vector's index would map to no turn at all after a reposition;
    # cleared, index i is turn `first_turn + i - 1` for the window just run.
    # Matches the strong-strong facility, which empties at the same point.
    if task.record_turn_times
        empty!(task.turn_times)
        sizehint!(task.turn_times, nturns)
    end
    # Capturing a whole machine tuple in the policy/shard closures makes their
    # types machine-sized and defeats the tracking kernel's own host barrier.
    # Small lines keep the original capture and allocation path.
    captured_elems = _capture_tracking_runtime(runtime_elems)
    captured_entries = _capture_tracking_entries(runtime_entries, captured_elems)
    result = try
        _with_resolved_policy(active) do
            # The divided-run refusal FIRST, before either receipt: it reads
            # only the rank count in force and the task's hooks, so a run
            # refused here leaves no receipt claiming it ran (it sat after both
            # receipts, inside `_execute_tracking_task!`, before; 2026-10-13
            # neighbour audit, U1-5). Every rank reads the same data and throws
            # alike, ahead of the shard collective below.
            _reject_unsharded_tracking_features(task, _read_tracking_runtime(captured_entries))
            # The turn-modulation entries of the compiled line: one walk, two
            # consumers, the artifact's /turn_modulation group and the
            # `:turn_modulation` receipt (docs/design/turn_modulation.md D7,
            # 5.6). Both per-run receipts -- `:tracking_turn_timing` and
            # `:turn_modulation` -- are recorded inside
            # `_execute_tracking_task!` immediately before the first turn, after
            # every refusal that can still stop the run with no turn tracked
            # (`_record_tracking_receipts!`; they sat here, ahead of all but
            # the divided-run refusal, until the 2026-10-16 neighbour audit,
            # U3-6).
            prov = _turn_modulation_entries(_read_tracking_runtime(captured_elems), 1)
            # Once per call, inside the policy scope: deriving the shard is a
            # collective, and every fold inside the run reads it from here
            # instead of paying for its own.
            _with_shard(rep, _mp_resolve_shard(length(rep))) do
                tune_state = _prepare_particle_tunes!(task, rep, _read_tracking_runtime(captured_entries))
                reset_state = _prepare_phase_space_reset!(task, rep, _read_tracking_runtime(captured_entries); turns=nturns)
                reset_state === nothing || (reset_state.running = true)
                tune_state === nothing || (tune_state.running = true)
                try
                    # The window's artifact in scope for a swap's `/beam_recipes` row (plan step 9 part (c)).
                    Base.ScopedValues.with(_WINDOW_RECIPE_ARTIFACT => task.artifact) do
                        _execute_tracking_task!(
                            task, rep, captured_entries, captured_elems, nturns, first_turn, policy;
                            turn_modulation=prov, segment_plan=segment_plan)
                    end
                finally
                    reset_state === nothing || (reset_state.running = false)
                    tune_state === nothing || (tune_state.running = false)
                end
            end
        end
    catch
        # A crashed run still flushes the loss accounting recorded so far: the
        # per-particle slots were written during tracking, and the file is the
        # artifact wanted most after a crash -- before this ran only on
        # success, so a blown-up run left no loss file at all (audit part 7,
        # T6). The stored turn is deliberately NOT advanced, matching the
        # docstring above.
        #
        # This runs OUTSIDE the policy scope, which is what makes it safe: an
        # exception is in flight, the ranks may not agree on having thrown,
        # and a collective issued by some of them would hang the rest. Outside
        # the scope every collective is its serial passthrough, so a crashed
        # run flushes what THIS rank saw -- the information that is actually
        # available -- rather than deadlocking trying to agree.
        #
        # Best-effort, and that is the whole point: an exception is already in
        # flight, and a failure of this flush must not REPLACE the error that
        # actually stopped the run. It did -- a `loss_log` on an unwritable
        # path surfaced an `HDF5.API.H5Error` while the real tracking error
        # was discarded, so the user debugged the wrong thing (2026-08-05_b
        # audit, U13-2).
        #
        # The accounting is reconciled ONCE and handed to both consumers, the
        # console report and the artifact's /losses group, as the success
        # path reconciles once: the artifact step recomputed it, two O(N)
        # non-finite reductions per crashed run (2026-10-18 comprehensive
        # audit, F-82). `nothing` when it could not be computed, said with a
        # warning; the loss rows are still written and the artifact still
        # closes.
        crash_summary = try
            if _has_phase_space_reset(runtime_entries)
                _finish_failed_reset_trial!(task, rep)
                nothing
            else
                _task_loss_summary(task, rep)
            end
        catch summary_error
            @warn "the crashed run's loss accounting could not be reconciled; the " *
                  "tracking error that stopped the run is the one below, and is the " *
                  "one to fix" summary_error
            nothing
        end
        try
            _report_losses(task, rep, crash_summary, task.artifact !== nothing)
        catch flush_error
            @warn "the crashed run's loss accounting could not be reported; the " *
                  "tracking error that stopped the run is the one below, and is the " *
                  "one to fix" flush_error
        end
        if task.artifact !== nothing && task.artifact.file !== nothing
            # Same best-effort rule for the artifact: flush what the run
            # produced (the losses recorded so far included, with the
            # reconciliation summary when it is computable), never replace
            # the error that stopped the run; then CLOSE it, whether or not
            # the write succeeded, so its lock is released (a failed write
            # skipped the close until F-77's fix, the same open-and-locked
            # shape the output tail below had).
            try
                if !_has_phase_space_reset(runtime_entries)
                    _ra_write_losses!(task.artifact, task.loss_record[],
                                      _aperture_s_positions(task.elements), crash_summary)
                end
            catch artifact_error
                @warn "the crashed run's loss rows could not be written to its artifact; " *
                      "the tracking error that stopped the run is the one below" artifact_error
            end
            _close_artifact_after_failure!(task.artifact)
        end
        rethrow()
    end
    # The output tail, INSIDE the policy scope, and that is not decoration:
    # the accounting below reduces and gathers across the ranks, and outside
    # the scope those collectives see a communicator of one -- so every rank
    # would report and write its own shard's answer as the beam's, silently.
    # Found by the step-3c gather returning only rank 0's loss rows; it
    # applies equally to the loss summary, which step 3b globalized here and
    # which was therefore not reached (docs/history/multi_process_step3c_2026_09_04.md).
    #
    # The stored turn advances only AFTER this tail completes (below): a
    # failure here is the failure -- an output that cannot be written must
    # raise, the task-observer rule -- and the documented turn rule holds for
    # it as for a crashed turn or a failed finalizer. Until the 2026-10-18
    # comprehensive audit (F-77) the turn was stored first, so a failed
    # /losses write left `next_turn` advanced against the docstring and the
    # artifact open with its lock held: the task's next execute! was refused
    # "already open" and a reader saw a live writer that was wedged. An
    # artifact such a failure leaves open is closed best-effort, outside the
    # scope as on the crash path, before the error propagates.
    try
        _with_resolved_policy(active) do
            _with_shard(rep, _mp_resolve_shard(length(rep))) do
                summary = _has_phase_space_reset(runtime_entries) ? nothing :
                          _global_loss_summary(_task_loss_summary(task, rep))
                # The console-quiet rule: with an artifact attached the
                # accounting goes into its /losses group (written just
                # below), so the summary is "on file".
                _report_losses(task, rep, summary, task.artifact !== nothing)
                # The window's exit reference (ruling 38): what `execute!(task, beam)` moves the beam to
                # once this returns, written as the `/beam_references` row's `current` and, when the
                # reference can move (a ramp or an accelerating line), recorded as the `:beam_references`
                # receipt; nothing is recorded for a fixed reference, so those records are unchanged.
                _record_beam_reference_outcome!(task, runtime_entries, policy, next_turn)
                if task.artifact !== nothing
                    # Success path: /losses is written under the replay rule
                    # from the cumulative record (`_ra_write_losses!`: a
                    # continued file's earlier rows kept below this window,
                    # this record's appended; 2026-10-19, F-57), then the
                    # artifact closes.
                    if !_has_phase_space_reset(runtime_entries)
                        _ra_write_losses!(task.artifact, task.loss_record[],
                                          _aperture_s_positions(task.elements), summary,
                                          first(_mp_current_shard(rep)); folded=true)
                    end
                    finalize_run_artifact!(task.artifact)
                end
            end
        end
    catch
        _close_artifact_after_failure!(task.artifact)
        rethrow()
    end
    task.next_turn[] = next_turn
    return result
end

"""
    _close_artifact_after_failure!(art) -> nothing

Best-effort close of a run artifact a failing path left open: the crash path
after its loss flush, and the success path's output tail when its /losses
write or close threw (2026-10-18 comprehensive audit, F-77: the artifact
stayed open with its lock held, the task's next `execute!` was refused
"already open" and a reader saw a live writer that was wedged). Runs OUTSIDE
the policy scope, as the crash flush does (a collective issued while the
ranks disagree on having thrown would hang), and never replaces the error in
flight: a failure here is a warning beside it. `finalize_run_artifact!`'s own
`finally` closes the file and releases the lock even when its ledger stamp
throws, so an artifact whose close itself failed reads as closed here and
nothing runs twice.
"""
function _close_artifact_after_failure!(art::Union{Nothing,RunArtifact})
    (art === nothing || art.file === nothing) && return nothing
    try
        finalize_run_artifact!(art)
    catch artifact_error
        @warn "the run's artifact could not be finalized after the run failed; the error " *
              "that stopped the run is the one below" artifact_error
    end
    return nothing
end

"""
The loss accounting of the WHOLE beam, not of this rank's shard.

Integer counts, so the cross-rank sum is exact whatever order it takes. Only
the success path globalizes: the crash path runs while an exception is in
flight and the ranks may not agree on having thrown, and a collective issued
by some of them would hang the rest -- so a crashed run reports what its own
rank saw, which is the information that is actually available.
"""
function _global_loss_summary(summary)
    summary === nothing && return nothing
    _mp_nranks() == 1 && return summary
    counts = Int[summary.particles, summary.live, summary.dead,
                 summary.logged, summary.unattributed]
    _mp_allsum!(counts)
    by_aperture = collect(Int, summary.by_aperture)
    isempty(by_aperture) || _mp_allsum!(by_aperture)
    return (particles=counts[1], live=counts[2], dead=counts[3],
            logged=counts[4], unattributed=counts[5],
            by_aperture=by_aperture, names=summary.names)
end

"""
Report the loss accounting at the end of a run.

A diagnostic nobody fires is not a diagnostic. `loss_summary` reconciles two
independent counts of how many particles are gone, and its whole point is
`unattributed` -- particles that went non-finite with no aperture responsible --
which is a signal the user did not ask for and therefore will not think to
query. So it is emitted automatically.

**Silent when nothing was lost.** A clean run prints nothing, which is what
keeps this usable in a test suite and a validation sweep. When a file was
requested the numbers go there instead, because a run that asked for an artifact
should not also chatter at the console.

`unattributed != 0` warns in either case. It means a particle died somewhere
there is no collimator -- a numerical blowup, an imaginary square root -- and
that should not be reachable only by opening an HDF5 file afterwards.
"""
function _report_losses(task::AbstractTask, rep, summary, wrote_file::Bool;
                        beam::Union{Nothing,Int}=nothing)
    summary === nothing && return nothing
    # One run, one report: every rank holds the same globalized summary, so a
    # rank that also printed it would print the same lines P times.
    _mp_is_root() || return nothing
    # A `StrongStrongTask` reports per beam and says which (2026-10-19, unit
    # R); a `TrackingTask` has one beam and no label, its lines unchanged.
    label = beam === nothing ? "" : "beam $(beam): "
    if summary.unattributed != 0
        @warn label * "particles were lost with no aperture responsible; a coordinate went " *
              "non-finite where nothing was collimating" unattributed = summary.unattributed dead = summary.dead logged = summary.logged
    end
    # `loss_report` was already honoured upstream, by not computing `summary` at
    # all; reaching here with one means reporting was asked for.
    (wrote_file || summary.dead == 0) && return nothing
    io = stdout
    println(io, label, "loss summary: ", summary.dead, " of ", summary.particles,
            " particles lost (", summary.live, " live)")
    if !isempty(summary.names)
        for (name, count) in zip(summary.names, summary.by_aperture)
            count == 0 && continue
            println(io, "  ", rpad(name, 24), count)
        end
    end
    summary.unattributed == 0 ||
        println(io, "  ", rpad("(unattributed)", 24), summary.unattributed)
    return nothing
end

"""
The task's loss accounting, or `nothing` when it was switched off.

Costs one `O(N)` non-finite reduction per `execute!` call -- not per turn -- and
runs even with no aperture in the line, because that is exactly the case where a
particle can go non-finite with nothing to blame.

`loss_report = false` skips the reduction itself rather than merely silencing
its output, which is the point of the switch: a caller stepping one turn at a
time pays the `O(N)` per call otherwise. **It therefore switches off the
detection, not just the printing** -- no `unattributed` warning, and no summary
in the loss file. That is a real trade and is why the default is on.
"""
function _task_loss_summary(task::TrackingTask, rep)
    task.loss_report || return nothing
    rep === nothing && return nothing
    return loss_summary(rep, task.loss_record[])
end

"""
Whether an observer records one row per PARTICLE rather than reducing the beam
to scalars. The scalar ones divide by REDUCING across the ranks; these divide
by GATHERING onto rank 0 through `_mp_gather_rows`, the seventh collective,
which step 3c added for exactly them. So a `true` answer is not a refusal: it
is a promise that the observer's `observe!` issues that gather on every rank
(`CoordinateSnapshotObserver` is the one that answers `true`, and does).

Specialised beside each observer that answers `true`. It was DECLARED beside a
refusal that read it, and step 3c retired both the refusal and its reader; the
docstring said otherwise until the 2026-09-06 neighbour audit.
"""
_observer_is_per_particle(::Any) = false

"""Whether the line carries an ACTION hook -- an arbitrary callback over the
rep it is handed. Line OBSERVERS are Octopus's own and divide; actions are the
user's and cannot be reasoned about."""
_has_line_actions(entries::Tuple) = any(e -> e isa LineActionEntry, entries)

"""
Whether any line observer runs on a `PredicateSchedule`. Its predicate is
user code handed the tracking context, and its answer gates a collective
(the moment observer's reduction, the snapshot observer's gather); a
predicate that answered differently on two ranks would leave one waiting at
a collective the other never issued. The design's rule is that such a
decision must be broadcast; until an observer schedule is, the predicate
schedule is refused at more than one rank alongside the actions (step 4b).
"""
_has_predicate_scheduled_line_observers(entries::Tuple) =
    any(e -> e isa LineObserverEntry && e.observer.schedule isa PredicateSchedule, entries)
_task_has_predicate_scheduled_observers(observers) =
    any(o -> _as_scheduled_observer(o).schedule isa PredicateSchedule, _hook_tuple(observers))

"""
Refuse, at more than one rank, the parts of a tracking task that are still
not divided.

Tracking divides by holding a shard (step 3a). The diagnostics that reduce the
beam to SCALARS divide by reducing across the ranks (step 3b). The ones that
emit a row per PARTICLE -- aperture loss rows, coordinate snapshots -- divide
by gathering onto rank 0, which owns the file (step 3c).

What is left is what Octopus cannot reason about: an ACTION is a callback the
user wrote, handed the rep this rank holds. Octopus cannot know whether it
means to see a shard, and a callback that computes a global quantity from one
would be quietly wrong. So actions are refused rather than guessed at, and a
user who wants one under a divided run has the rank accessors to write it
against and can say so by dividing the work themselves.

Line OBSERVERS are Octopus's own and divide -- except on a `PredicateSchedule`,
whose predicate is user code and whose answer gates a collective, so it is
refused alongside the actions (step 4b) and is in the `blocked` list below.
"""
function _reject_unsharded_tracking_features(task, runtime_entries)
    _mp_nranks() > 1 || return nothing
    blocked = String[]
    isempty(task.actions) ||
        push!(blocked, "task actions")
    _has_line_actions(runtime_entries) &&
        push!(blocked, "line actions")
    _task_has_predicate_scheduled_observers(task.observers) &&
        push!(blocked, "observers on a PredicateSchedule")
    _has_predicate_scheduled_line_observers(runtime_entries) &&
        push!(blocked, "line observers on a PredicateSchedule")
    isempty(blocked) && return nothing
    throw(ArgumentError(
        "this TrackingTask carries " * join(blocked, ", ", " and ") *
        ", which a run divided across the $(_mp_nranks()) ranks in force " *
        "refuses by design: each is user code handed one rank's shard, and " *
        "an action would report its answer as the whole beam's while a " *
        "schedule predicate gates a collective the ranks must all issue. " *
        "Run one rank, use CPUThreadsExecutionPolicy, or drop them."))
end

"""
    _fast_tracking_path(task, runtime_entries) -> Bool

The one predicate that decides the fast loop: no actions, no observers, no
per-turn line hooks (turn modulation included) and no run artifact, so the
loop that skips the host-side `update_line` and the recorder is taken only
where neither has anything to do. The `:tracking_turn_timing` receipt's
`fast_path` and the branch itself both call this; before the 2026-10-16
neighbour audit (lead U3-5) the four-clause conjunction was written out twice.
"""
_fast_tracking_path(task, runtime_entries) =
    isempty(task.actions) && isempty(task.observers) &&
    !_has_line_hooks(runtime_entries) && task.artifact === nothing &&
    !_has_phase_space_reset(runtime_entries) && !_has_particle_tunes(runtime_entries) &&
    !_has_explicit_segments(task.policy)

# A CUDA policy whose `segments` is resolved against the task's placements (`SegmentCuts`, `SubLines`):
# its cuts are applied by the plan builder, as an in-line hook's are, so the fast loop is not taken
# (docs/design/gpu_line_segments.md, D5).
_has_explicit_segments(policy) = policy isa CUDAExecutionPolicy && _explicit_segments(policy.launch.segments)

"""
    _record_tracking_receipts!(task, runtime_entries, policy, turns, first_turn, prov)

The two per-run receipts of a `TrackingTask`, recorded immediately before its
first turn (the output receipt `:tracking_output` beside them, by the caller,
since F-80), AFTER every refusal that can still stop the run with no turn
tracked: the divided-run refusal in `execute!`, and in
`_execute_tracking_task!` the hidden-strong-beam refusal, the artifact's
prepare (a luminosity-label mismatch, a provenance-slot collision), the
observers' prepare (a duplicate probe name) and the `:fused`-on-CUDA refusal
-- so a refused run leaves no receipt claiming it ran (2026-10-16 neighbour
audit, U3-6: both receipts sat in `execute!` ahead of all but the first, as
U1-5 had moved only that one). `:tracking_turn_timing` carries the window and
whether the fast loop is taken (`_fast_tracking_path`, the one predicate this
receipt and the branch both read, so the pin is non-vacuous: it is the only
way a test can assert the instrument ran on the loop the benchmark takes).
`:turn_modulation` (the stage-1 record, docs/history/turn_modulation_stage1_2026_10_12.md
section 2; the design's 5.6 is the table rule) is recorded only when the line
has a modulated element, so an unmodulated run's ledger is unchanged, and
names the window RESOLVED for this call -- not the turns completed: a crash at
turn 2 of 5 still leaves a receipt saying turns = 5, as the ledger row written
at prepare does, the ledger's current_turn carrying the progress (U1-3).
"""
function _record_tracking_receipts!(task, runtime_entries, policy, turns::Int, first_turn::Int64,
                                    prov::AbstractVector, segment_plan::NamedTuple=_NO_TASK_SEGMENT_CUTS)
    _record_execution!(:tracking_turn_timing, backend_type(policy), (
        record_turn_times=task.record_turn_times,
        turns=turns,
        fast_path=_fast_tracking_path(task, runtime_entries),
        # the explicit CUDA cuts the plan applied (D9): start positions, each segment's first placement,
        # and the `SubLines` pieces cut back, deeper or by size; empty without an explicit form; and the
        # explicit form itself in its own spelling (`:auto` without one), since the launch then sees `:auto`
        # (reviewer R3's lead R3-8)
        segment_cuts=segment_plan.cuts, segment_paths=segment_plan.paths, segment_fallback=segment_plan.fallback,
        segment_rule=segment_plan.rule,
    ))
    isempty(prov) || _record_execution!(:turn_modulation, backend_type(policy),
                                        (elements = prov, first_turn = first_turn, turns = turns))
    # What this line's compile bound (`_bind_line_entries`): the aperture
    # count and whether a loss record is attached, the surveyed cavities, the
    # circumference `ds_turn` wraps, and the inert collision markers (R2,
    # 2026-11-26) -- the TrackingTask twin of `:strong_strong_line_binding`,
    # read from the compile cache `_runtime_entries` filled before this call.
    cached = task.runtime_entries_cache[]
    cached === nothing || _record_execution!(:tracking_line_binding, backend_type(policy), cached[6])
    # The strong beams' scales this compile resolved (design S8) with the
    # tracked beam's factors they came from: one receipt per execute! whose
    # line holds a strong beam, like the turn-modulation receipt, carrying
    # what the run used rather than what was requested.
    if cached !== nothing && !isempty(cached[8])
        f = cached[7]
        _record_execution!(:strong_beam_scale, backend_type(policy),
            (elements=cached[8],
             weak=f === nothing ? nothing :
                  (charge=f.charge, r0=f.r0, mc2=f.mc2, E0=f.E0, npart=f.npart, npart_given=f.npart_given,
                   E0_current=get(f, :E0_current, f.E0)),
             n_macro=f === nothing ? nothing : f.n_macro))
    end
    return nothing
end

function _execute_tracking_task!(task, rep, runtime_entries, runtime_elems,
                                 turns::Int, first_turn::Int64, policy;
                                 turn_modulation::AbstractVector=Any[],
                                 segment_plan::NamedTuple=_NO_TASK_SEGMENT_CUTS)
    segment_cuts = segment_plan.cuts
    # Large captures enter as Ref{Any}; reading here bounds this function's
    # specialization while small tuples retain their original concrete route.
    runtime_entries = _read_tracking_runtime(runtime_entries)
    runtime_elems = _read_tracking_runtime(runtime_elems)
    # `_reject_unsharded_tracking_features` ran in `execute!` (U1-5); the fast
    # loop has no refusal of its own, so the receipts come right before it.
    if _fast_tracking_path(task, runtime_entries)
        # Clearing and disabling particle_tunes can leave its epoch manager
        # on an otherwise ordinary line. This is still an admitted execution:
        # a later failure must retain losses from this beam, not restore the
        # previous owner's record as though tracking never began.
        tune_state = task.particle_tunes[]
        tune_state === nothing || (tune_state.admission += 1)
        # The task's output receipt (S4-10): no artifact on this path (it is a
        # term of the fast-path gate), so it records the output disabled and
        # the loss-report switch the accounting below reads.
        _record_execution!(:tracking_output, backend_type(policy),
                           _ra_task_output_receipt(nothing, nothing; loss_report=task.loss_report))
        _record_tracking_receipts!(task, runtime_entries, policy, turns, first_turn, turn_modulation)
        _execute_fast_tracking_turns!(
            rep, runtime_elems, turns, first_turn, policy,
            with_index_offset(TrackingContext(), first(_mp_current_shard(rep))),
            task.record_turn_times, task.turn_times, backend_type(policy))
        return rep
    end
    # `first_turn`, not just the count: `should_run` is handed the ABSOLUTE turn
    # (`first_turn + offset` below), so a planner filtering against `0:turns-1`
    # disagrees with it on every execute! after the first.
    art = task.artifact
    reset_state = _has_phase_space_reset(runtime_entries) ? task.phase_space_reset[] : nothing
    # WRAPPER-AWARE since 2026-09-08. This scan feeds three things -- the beam
    # list, the artifact's channel labels and the per-turn push loop -- so all
    # three were equally blind to a wrapped beam, and fixing only the isolation
    # predicate would have left an artifact with channels it never filled. The
    # order is line order, matching `fusedTrackLuminous`' accumulator order.
    strong_beams = art === nothing ? () : _strong_beams_of(runtime_elems)
    # A WRAPPED strong beam is invisible to the scan above: a sub-line compiles
    # to a `CompositeLine`, an alignment parameter to a `MisalignedElement` and a
    # reference tilt to a `RefTilted`, so `e isa ThinStrongBeam` is false for
    # any of them, `requires_isolated_tracking` never fires, no `IsolatedSegment` is
    # built, `last_luminosity` is never written, and the artifact opens with NO
    # luminosity channel. Not a wrong number -- no number and no error, which is
    # this repository's worst failure shape ("nothing was lost" reading as
    # "nothing was recorded"). Measured 2026-09-07: a flat line yields 1 visible
    # strong beam, 3 segments and a luminosity of 1.76e-13; the same beam inside
    # `BeamLine("inner", sb)` yields 0 visible, 1 segment and nothing at all. No
    # test in the suite placed a strong beam inside a line, which is why it
    # survived.
    #
    # Refused rather than papered over. Making the beam VISIBLE is not enough on
    # its own: a composite's call operator delegates to `fusedTrack`, which drops
    # the luminosity the kernel already computes, so the number would still not
    # arrive. The real fix is to thread luminosity through fusion (todo row);
    # until then this is loud.
    # Refused for the ISOLATED route only (2026-09-08). A wrapper cannot be taken
    # apart to isolate the element inside it -- rigid-body misalignment is the
    # whole point of a sub-line -- so on that route a wrapped beam would get a
    # channel that is never written. The FUSED route serves it correctly,
    # because luminosity flows out through each wrapper's own forwarding.
    if art !== nothing && task.luminosity_tracking === :isolated
        hidden = _count_hidden_strong_beams(runtime_elems)
        hidden == 0 || throw(ArgumentError(
            "this line has $(hidden) strong-beam element(s) hidden behind a " *
            "wrapper -- a sub-line, a misalignment (any of x_offset, y_offset, " *
            "tilt, ...), or a reference tilt -- and their luminosity CANNOT be " *
            "recorded: a wrapped element is invisible to the per-element " *
            "luminosity isolation, so the artifact would open with no " *
            "/luminosity channel for them and report nothing rather than fail. " *
            "Place the strong beam at the top level of the line with no " *
            "alignment parameters set, pass luminosity_tracking = :fused (the " *
            "fused route carries luminosity through wrappers), or drop the " *
            "artifact if you do not need the luminosity channel."))
    end
    # The ramp's run checks (docs/theory/reference_ramp.md, section 3): the
    # design reference the machine saves for the tracked lattice (amendments
    # 26 and 27 of the API migration design note; none saved for a lattice
    # task warns once in `_start_reference_ramp!`, after the last refusal),
    # the cavities' normalisation and the knob's value
    # refused by name BEFORE the artifact opens, commits or records anything,
    # and the companion knobs set for the first turn before the machine
    # snapshot below is rendered, so the snapshot's knob values are the
    # window's; the window's receipt follows the per-run receipts.
    ramp = _reference_ramp_of(runtime_entries)
    ramp === nothing || _check_reference_ramp_run(ramp, task, first_turn)
    # The per-strong-beam luminosity channels (plan step 9, owner decision 17):
    # labelled by the strong-beam element's own name where it has one (the
    # positional `strong_beam_<i>` otherwise), each with its element's centre
    # arc length `s`, from the one arc walk checked against `strong_beams`
    # (`_weak_strong_channels`). Computed once for the prepare, the push loop
    # and the output receipt below; the prepare rewrites `labels` in place to
    # the positional labels a continued file written before kept. `nothing`
    # without an artifact.
    channels = art === nothing ? nothing :
               _weak_strong_channels(task.elements, strong_beams, task.reported_channel_clash)
    labels = channels === nothing ? nothing : channels.labels
    if art !== nothing
        # The artifact opens BEFORE the observers prepare, because named probes
        # bind to it during their prepare through the active-artifact scope.
        # The receipt's entries are the artifact's: one walk, two consumers
        # (docs/design/turn_modulation.md D7, 5.6). The recorder's columns --
        # each modulated element's active slot indices and nominals -- come
        # from the sibling walk over the same compiled line
        # (docs/design/turn_modulation_record.md D3, D5).
        # The apertures this task records losses for (its loss record's names;
        # none when the line has no aperture): a continued file's /losses must
        # name exactly these, as its luminosity groups must match the labels
        # (2026-10-19 fix batch, F-57).
        record = task.loss_record[]
        # The window's `/beam_recipes` entries (plan step 9 part (c)): the executing beam's recipe, or the
        # adopted recipe of the bare representation, rendered before the prepare so a recipe the codec refuses
        # stops the run before the artifact opens; written beside the `/beam_references` row below.
        recipe_entries = _ra_window_beam_recipes((something(_executing_beam(1), rep),))
        prepare_run_artifact!(art, labels, Int(first_turn), Int(turns);
                              turn_modulation=turn_modulation,
                              turn_modulation_columns=_turn_modulation_columns!(Any[], runtime_elems),
                              aperture_names=record === nothing ? String[] : aperture_names(record),
                              task_kind=string(nameof(typeof(task))),
                              machine=task.machine, machine_cache=task.machine_snapshot_cache,
                              channel_attrs=channels.attrs, positional_labels=channels.positional)
        # The window's `/beam_references` row (API migration stage 6, ruling 41): the executing beam's
        # references as the window starts, the design reference the task's machine saves for its lattice,
        # and the source of the reference's motion; completed by the success path.
        _ra_write_beam_references!(art, [_beam_reference_row(_executing_beam(1), 1, _reference_source(task, ramp),
                                                             _saved_design_reference(task.machine, task.source_lattice))])
        _ra_write_window_beam_recipes!(art, recipe_entries, first_turn)
    end
    _bind_phase_space_reset_window!(reset_state, task, first_turn, turns)
    Base.ScopedValues.with(_ACTIVE_RUN_ARTIFACT => art,
                           _ACTIVE_PROBE_S_MAP =>
                               (art === nothing ? nothing :
                                _line_probe_placements(task.elements))) do
        prepare_observers!(task.observers, runtime_elems; turns=turns, first_turn=first_turn)
        prepare_line_observers!(runtime_entries; turns=turns, first_turn=first_turn)
    end
    _warn_unfireable_schedules(
        _run_scheduled_hooks((observers=task.observers, actions=task.actions), runtime_entries),
        turns, first_turn)
    # The artifact's luminosity channel needs the same diagnostic isolation
    # the luminosity observer requests; constant over the window, so hoisted.
    artifact_diagnostics = art !== nothing && !isempty(strong_beams)
    # The luminosity route is decided HERE, at the consumer boundary, not in the
    # constructor: `policy=nothing` defers the backend to `execute!`, so a
    # construction-time check could not know it and would read as covered while
    # never firing.
    #
    # REFUSED, not degraded, on a device. The fused route is CPU-only and will
    # stay that way: measured 2026-09-08 on this box, the split costs nothing on
    # CUDA (0.96x, marginally FASTER than fusing) because the device's isolated
    # path is async kernel launches plus an on-device reduction rather than
    # extra passes through a host chunk grid. Warning and falling back would
    # leave the numbers right and the request silently unmet -- and a timing
    # comparison would then measure the other route without saying so, which is
    # the defect class AGENTS.md names first.
    #
    # Only when a route is actually TAKEN. With no artifact or no strong beam
    # neither route runs, so there is no request to ignore.
    if artifact_diagnostics && task.luminosity_tracking === :fused &&
       backend_type(policy) !== CPUThreadsBackend
        throw(ArgumentError(
            "luminosity_tracking = :fused is implemented for the CPU " *
            "threads backend only, and this task resolved to " *
            "$(backend_type(policy)). The device keeps the isolated route " *
            "deliberately -- the split costs nothing there. Either run on a " *
            "CPU policy, or pass luminosity_tracking = :isolated."))
    end
    # The last refusal is behind us: the artifact commits the window -- the
    # replay rule applied to every channel and bound probe at once, now that
    # every bind has validated (2026-10-19 fix batch, F-56/F-58; before it the
    # prepare truncated the channels and each bind its own group, so a
    # refusal here left the earlier groups cut back) -- then the per-run
    # receipts, then the route's.
    art === nothing || commit_run_artifact!(art)
    if reset_state !== nothing
        reset_state.admission += 1
        _start_reset_trial_window!(reset_state.ledger)
    end
    tune_state = task.particle_tunes[]
    tune_state === nothing || (tune_state.admission += 1)
    # The task's output receipt (2026-10-16 fix batch, S4-1/S4-10): the path
    # and the luminosity channels the artifact opened with, and the
    # loss-report switch; the artifact's own resolution is the
    # `:run_artifact_output` receipt its prepare recorded. Recorded HERE,
    # after the last refusal, beside the two per-run receipts: it sat right
    # after the prepare until the 2026-10-18 comprehensive audit (F-80), so a
    # duplicate probe name -- the observers' prepare refusal -- left
    # `[:run_artifact_output, :tracking_output]` with no turn tracked, a
    # receipt claiming a run where the stated rule says a refused run leaves
    # none.
    # The labels applied are rank 0's decision -- a continued file's
    # positional labels win there, read from the file only rank 0 opens -- so
    # a non-root rank records `channels = nothing`, said rather than guessed,
    # as `:run_artifact_output` records `continued` and `execution` (plan step
    # 9, review lead R1-6: a non-root rank listed the labels requested).
    _record_execution!(:tracking_output, backend_type(policy),
                       _ra_task_output_receipt(art, _mp_is_root() ? labels : nothing;
                                               loss_report=task.loss_report))
    _record_tracking_receipts!(task, runtime_entries, policy, turns, first_turn, turn_modulation, segment_plan)
    ramp === nothing || _start_reference_ramp!(ramp, task, policy, first_turn, turns)
    if artifact_diagnostics
        # The route that ACTUALLY ran, not the one requested: a receipt naming
        # the request would pass while the run took the other path.
        _record_execution!(:tracking_luminosity_route, backend_type(policy), (
            luminosity_tracking=task.luminosity_tracking,
            beams=length(strong_beams),
        ))
    end
    tracking_completed = false
    try
        # Same global keying as the fused path: an element that draws per
        # particle must draw the same numbers whether the beam is divided or
        # not. (Reachable at one rank today; step 3b opens this path to more.)
        base_ctx = with_index_offset(TrackingContext(),
                                     first(_mp_current_shard(rep)))
        # The other of the two turn loops; see `_execute_fast_tracking_turns!`
        # for why both must carry this and why that one takes the flags
        # positionally.
        _record_turns = task.record_turn_times
        _turn_backend = backend_type(policy)
        _open_turn_boundary(_record_turns, _turn_backend)
        # The turn-modulation series recorder of this line (beam 1), or
        # `nothing`: no artifact, `record_turn_modulation` off, a non-root rank
        # or no modulated element. Resolved once; the segments' recording hook
        # fills it in line order and `_tm_end_turn!` closes each turn's row
        # (docs/design/turn_modulation_record.md D5-D8). The fast loop has no
        # sink because it is never taken with an artifact (its predicate in
        # `_execute_tracking_task!` requires `task.artifact === nothing`).
        _tm_sink = _turn_modulation_sink(art, 1)
        # Hoisted out of the turn loop (U1-3): the per-turn plan key consults
        # the hooks only, never the heterogeneous entries tuple.
        hook_entries = _line_hook_entries(runtime_entries)
        # The ramp's live bindings (docs/theory/reference_ramp.md, section 3): a
        # ReferenceRamp assigns the reference knob at the end of a turn, and the
        # line is recompiled before the next turn tracks. These four are
        # rebound inside the loop and nowhere else, under fresh names, so no
        # closure above (the prepare's scoped block) captures a rebound
        # variable (the Core.Box tripwire); without a ramp they are the
        # bindings compiled before the loop, read every turn as before.
        live_entries = runtime_entries
        live_elems = runtime_elems
        live_hooks = hook_entries
        live_beams = strong_beams
        recompiles = 0
        # The ramp's route (API migration stage 6, ruling 37; `_preparation`,
        # decided once per compile). On the PREPARED route the knob still moves
        # per step, but the line is not recompiled for it: each turn's plan
        # receives the program's record for the turn (`_ramp_reference_at`)
        # and the prepared cavities rebuild their nominal from it, so the stale
        # test becomes "the knob epoch moved by something other than the
        # ramp's own assignments". The ramp marks the epoch before and after
        # its own assignments (`ramp.epochs`, `apply_action!`): `settled_epoch`
        # is the mark AFTER the previous turn's ramp and is compared at the
        # next turn's top (a task-level action or an observer that moved a
        # knob), and a mark BEFORE that is not the settled epoch is a move made
        # inside the plan by a line-placed action before the ramp's segment
        # (`foreign_move`; review lead R6-1 of the stage-6 review, which found
        # the epoch read after the plan absorbing such a move). Either kind
        # recompiles at the next turn's top, where the recompile route's own
        # per-step recompile picks it up, and an undisturbed window counts 0.
        # The RECOMPILE route keeps today's per-step recompile, bit for bit.
        # (`_prepared_fold`: the fold is entered only when a cavity was
        # rewrapped; a knob-independent line on the prepared route keeps the
        # plain hook and today's per-turn cost.)
        prepared = ramp !== nothing && _prepared_fold(task)
        settled_epoch = knob_epoch()
        foreign_move = false
        # The ramp's epoch marks, bound ONCE with their type: `ramp` is the
        # `Any`-typed find of `_reference_ramp_of`, and a per-turn `ramp.epochs[]`
        # on it was a dynamic read whose boxed tuple cost 256 bytes a turn on
        # the 4-entry ring (`perf6`, the pair-5+6 correction batch).
        ramp_marks = ramp === nothing ? nothing : (ramp::ReferenceRamp).epochs
        for offset in 0:(turns - 1)
            turn = first_turn + offset
            _turn_t0 = _record_turns ? time_ns() : UInt64(0)
            ctx = with_turn(base_ctx, turn)
            # The turn's plan resolved and its kernels pre-flighted BEFORE the turn's task-level actions run
            # (reviewer R3's lead R3b-2: a refusal after an action had moved the beam left it moved, and a retry
            # applied the action twice). Only a task with actions needs it; the lookup below then finds the plan
            # cached unless an action changed which hooks are active or a recompile emptied the cache, when the
            # new plan is pre-flighted at its build, before the turn's first segment.
            isempty(task.actions) || _tracking_turn_plan!(task, live_entries, live_hooks, ctx, artifact_diagnostics,
                                                         reset_state, tune_state, segment_cuts, rep, policy)
            run_actions!(task.actions, ctx, rep)
            if ramp !== nothing && (prepared ? (foreign_move || _prepared_entries_stale(task, settled_epoch)) :
                                               _runtime_entries_stale(task))
                # One Ref read per turn; the recompile only when an epoch moved
                # (the ramp's step at the end of the previous turn on the
                # recompile route, a foreign move on the prepared one). The
                # compile cache empties the plan cache, so the plans are
                # rebuilt below; the route is re-read with the compile.
                live_entries = _runtime_entries(task, rep)
                live_elems = _physics_line(live_entries)
                live_hooks = _line_hook_entries(live_entries)
                live_beams = art === nothing ? () : _strong_beams_of(live_elems)
                recompiles += 1
                prepared = _prepared_fold(task)
                # The recompile read every knob as it stands: the foreign move
                # is consumed and the epoch settles here.
                foreign_move = false
                settled_epoch = knob_epoch()
            end
            plan = _tracking_turn_plan!(task, live_entries, live_hooks, ctx, artifact_diagnostics,
                                        reset_state, tune_state, segment_cuts, rep, policy)
            # The ledger's live-progress column, set BEFORE any channel push
            # (the strong-strong loop's ordering, owner-observed 2026-08-19):
            # a capacity-boundary flush of the series or of a probe's rows
            # fires DURING this turn and must persist THIS turn. Assigned
            # after the observers until the 2026-10-16 neighbour audit (U5-1),
            # when nothing but the luminosity flush persisted it anyway.
            art === nothing || (art.current_turn = Int64(turn))
            _tm_begin_turn!(_tm_sink)
            _execute_tracking_plan_turn!(rep, plan, policy, ctx; sink=_tm_sink,
                                         reference=prepared ? _ramp_reference_at(ramp, turn) : nothing)
            _tm_end_turn!(_tm_sink, turn)
            if prepared
                # The ramp, the plan's last segment, marked the epoch before and
                # after its own assignments: a mark before that is not the
                # settled epoch is a move by something else inside this plan
                # (a line-placed action), foreign, recompiled at the next
                # turn's top; the epoch settles on the mark after.
                before, after = ramp_marks[]
                foreign_move |= before != settled_epoch
                settled_epoch = after
            end
            # The turn's luminosity rows BEFORE the task-level observers (plan
            # step 9, owner decision 17 (i)): the values were stored while the
            # strong beams tracked, so an observer of this turn -- one calling
            # `save_run_artifact` among them -- finds every product of the turn
            # pushed; until then the rows followed the observers, and a save
            # from an observer at turn k held the luminosity through k - 1.
            if art !== nothing
                for (i, elem) in enumerate(live_beams)
                    lum = luminosity(elem, ctx, rep)
                    # The positive filter, per element (carried over
                    # from the retired text observer): a strong beam whose
                    # luminosity diagnostic is off reports 0.0 and gets no
                    # row on its axis. The channel's label as the prepare
                    # applied it (`_weak_strong_channels`).
                    lum > 0.0 && push_luminosity!(art, (labels::Vector{String})[i],
                                                  turn, Float64(lum))
                end
            end
            run_observers!(task.observers, ctx, rep)
            reset_state === nothing || _finish_reset_trial!(
                reset_state.ledger, rep, task.loss_record[], art;
                completed=true, folded=true,
                shard_offset=first(_mp_current_shard(rep)))
            _stamp_turn!(_record_turns, task.turn_times, _turn_t0, _turn_backend)
        end
        ramp === nothing || _record_execution!(:reference_ramp_recompiles, backend_type(policy),
                                               (name=ramp.name, recompiles=recompiles, turns=turns))
        tracking_completed = true
    finally
        # Nested so the line observers are finalized even when a task-level
        # finalizer throws; each helper already finishes its own list before
        # rethrowing its first error (audit part 7, T7).
        #
        # The two paths differ, and the difference is the fix (2026-08-05_b
        # audit, U13-3):
        #
        #   tracking SUCCEEDED -- a finalizer failure IS the failure. It means
        #     an output could not be closed or written, so it must raise;
        #     swallowing it would lose data silently.
        #   tracking FAILED -- an exception is already in flight, and Julia's
        #     `finally` semantics make a throw here REPLACE it. A broken
        #     observer finalizer hid the physics error that stopped the run
        #     (measured: `FINALIZER_ERROR` surfaced, the real error vanished).
        #     Finalize best-effort and warn; never mask the primary error.
        if tracking_completed
            try
                finalize_observers!(task.observers)
            finally
                _finalize_line_observers!(runtime_entries)
            end
        else
            try
                finalize_observers!(task.observers)
            catch finalize_error
                @warn "an observer finalizer failed while another error was \
                       already propagating; the error that stopped the run is \
                       the one below" finalize_error
            end
            try
                _finalize_line_observers!(runtime_entries)
            catch finalize_error
                @warn "a line-observer finalizer failed while another error was \
                       already propagating; the error that stopped the run is \
                       the one below" finalize_error
            end
        end
    end
    return rep
end

"""
    _run_scheduled_hooks(task_hooks::NamedTuple, entries::Tuple) -> Vector{NamedTuple}

Every scheduled hook of one run with where it sits, derived from `_HOOK_KINDS`:
for each kind, the task-level hooks of `task_hooks` under the kind's
`task_field` (`(observers=task.observers, actions=task.actions)`; each already
its scheduled wrapper, `classify_task_hooks` wraps the bare forms) and the
in-line entries of that kind among the compiled line's hook entries
(`_line_hook_entries(entries)`), in line order. Each row: `placement` (`:task`
or `:line`), `kind`, `field` (the wrapper's hook field), `hook` (the
`ScheduledObserver` or `ScheduledAction`, whose `schedule` every row carries)
and `index` (the line hook index, 0 at task level). A task kind without
task-level hooks passes empty tuples.
"""
function _run_scheduled_hooks(task_hooks::NamedTuple, entries::Tuple)
    hooks = NamedTuple[]
    for k in _HOOK_KINDS, hook in _hook_tuple(getfield(task_hooks, k.task_field))
        push!(hooks, (placement=:task, kind=k.kind, field=k.field, hook=hook, index=0))
    end
    for entry in _line_hook_entries(entries), k in _HOOK_KINDS
        entry isa k.entry || continue
        push!(hooks, (placement=:line, kind=k.kind, field=k.field,
                      hook=getfield(entry, k.field), index=entry.hook_index))
    end
    return hooks
end

"""
    _warn_unfireable_schedules(hooks::AbstractVector, turns, first_turn)

Warn, once per `execute!`, about every scheduled hook of the run that cannot
fire anywhere in the requested window.

A `ScheduledObserver(obs, AtTurns([500]))` on a `turns = 10` run observed
nothing and said nothing -- the run looked complete and the output file was
empty or absent (2026-08-05_b audit, U13-6). `execute!` already hands the
prepare step both `turns` and `first_turn`, so the driver has exactly what a
warning needs; nothing was asking the question. `hooks` is the ONE
enumeration of the run's scheduled hooks (`_run_scheduled_hooks`, every kind
of `_HOOK_KINDS` at both placements): the check read the task-level observers
alone until the 2026-10-18 comprehensive audit (F-76), so a line-placed
observer, a task action and a line action on the same schedule ran silently.
The warning names each hook -- placement, kind, type, line hook index,
schedule -- in its `hooks` keyword, with `turns` and `first_turn` beside it
(F-83: the `\\` of the old message sat outside the string literal, so
`schedule = schedule \\ turns = turns` was one keyword argument and the
record printed a closure for the schedule and no `turns`). One warning per
run, at most four per process (`maxlog`), so a chunked long run whose
schedule lies in a later chunk is told, not flooded.

Only a schedule that yields a KNOWN, empty set of turns is reported. A planner
that cannot enumerate its turns (a predicate schedule) says nothing, because
"unknown" is not "empty".
"""
function _warn_unfireable_schedules(hooks::AbstractVector, turns::Integer, first_turn::Integer)
    turns > 0 || return nothing
    labels = String[]
    for h in hooks
        planned = _scheduled_turns(getfield(h.hook, :schedule), turns, first_turn)
        planned === nothing && continue          # not enumerable: say nothing
        isempty(planned) || continue
        push!(labels, _hook_label(h))
    end
    isempty(labels) && return nothing
    msg = "$(length(labels)) scheduled hook(s) cannot fire in this run: each schedule selects " *
          "no turn of the requested window (turns = $(turns), starting at the absolute turn " *
          "$(first_turn)), so the hook will observe or act nowhere and its output will be " *
          "empty or absent. Check each schedule against `turns` and the absolute `start_turn`."
    @warn msg hooks = labels turns = turns first_turn = first_turn maxlog = 4
    return nothing
end

# "task-level observer BPMObserver on AtTurns(Set([500]))",
# "in-line action BeamSwapAction (line hook 2) on AtTurns(Set([500]))".
_hook_label(h::NamedTuple) =
    (h.placement === :task ? "task-level " : "in-line ") * String(h.kind) * " " *
    string(nameof(typeof(getfield(h.hook, h.field)))) *
    (h.placement === :line ? " (line hook $(h.index))" : "") *
    " on " * sprint(show, getfield(h.hook, :schedule))

# `record`, `times` and `backend` are REQUIRED POSITIONAL parameters, not
# keywords with defaults, and that is deliberate. `TrackingTask` has TWO turn
# loops -- this one and the general loop in `_execute_tracking_task!` -- with one
# caller each, and the witnesses for them disagree: the weak-strong harness
# always attaches an artifact and so takes the GENERAL loop, while
# `profiling/benchmark_track_cpu.jl` builds a bare task and takes THIS one. An
# implementer who instruments only the general loop gets a green harness, a
# green MPI arm, a plausible per-turn series, and a permanently empty vector for
# the very case the instrument was added for. Required parameters make that
# omission a compile error instead of a silent hole (2026-09-07).
function _execute_fast_tracking_turns!(rep, runtime_elems, turns::Int,
                                       first_turn::Int64, policy,
                                       base_ctx::TrackingContext,
                                       record::Bool, times::Vector{Float64},
                                       backend)
    if length(runtime_elems) > _HOST_FUSION_LIMIT
        return _execute_large_tracking_turns!(rep, runtime_elems, turns,
            first_turn, policy, base_ctx, record, times, backend)
    end
    _open_turn_boundary(record, backend)
    for offset in 0:(turns - 1)
        turn = first_turn + offset
        t0 = record ? time_ns() : UInt64(0)
        ctx = with_turn(base_ctx, turn)
        # PURE per-turn update (design 4.4): rebind the local to the rebuilt
        # tuple -- same type, zero allocation -- and track that one. Nothing is
        # mutated in place; the rebound tuple carries a rule's successor. The
        # plain hook, never the recording one: this loop is taken only without
        # an artifact (see the predicate in `_execute_tracking_task!`), so there
        # is no series to record here and the general loop owns the recorder.
        runtime_elems = update_line(runtime_elems, ctx)
        track!(rep, runtime_elems, 1, policy, ctx)
        _stamp_turn!(record, times, t0, backend)
    end
    return nothing
end

@inline function _capture_tracking_runtime(entries)
    return _host_fusion_large(typeof(entries)) ? _capture_large_tracking_runtime(entries) : entries
end
Base.@nospecializeinfer _capture_tracking_runtime(@nospecialize(entries::_LongHostTuple)) = Ref{Any}(entries)
Base.@nospecializeinfer _capture_large_tracking_runtime(@nospecialize(entries)) = Ref{Any}(entries)
@inline _capture_tracking_entries(entries, captured_elems) = _capture_tracking_runtime(entries)
Base.@nospecializeinfer _capture_tracking_entries(@nospecialize(entries), ::Base.RefValue{Any}) =
    _capture_large_tracking_runtime(entries)
_read_tracking_runtime(entries) = entries
_read_tracking_runtime(entries::Base.RefValue{Any}) = entries[]

Base.@nospecializeinfer function _execute_large_tracking_turns!(rep, @nospecialize(runtime_elems),
        turns::Int, first_turn::Int64, policy, base_ctx::TrackingContext,
        record::Bool, times::Vector{Float64}, backend)
    _open_turn_boundary(record, backend)
    for offset in 0:(turns - 1)
        turn = first_turn + offset
        t0 = record ? time_ns() : UInt64(0)
        ctx = with_turn(base_ctx, turn)
        runtime_elems = update_line(runtime_elems, ctx)
        track!(rep, runtime_elems, 1, policy, ctx)
        _stamp_turn!(record, times, t0, backend)
    end
    return nothing
end

function _task_execution_window(stored_turn::Int64, turns::Integer, start_turn)
    turns >= 0 || throw(ArgumentError("turns must be non-negative; got $(turns)"))
    nturns = try
        Int(turns)
    catch error
        error isa InexactError || rethrow()
        throw(ArgumentError("turns must fit in Int; got $(turns)"))
    end
    first_turn = if start_turn === nothing
        stored_turn
    elseif start_turn isa Integer
        start_turn >= 0 || throw(ArgumentError(
            "start_turn must be non-negative; got $(start_turn)"))
        try
            Int64(start_turn)
        catch error
            error isa InexactError || rethrow()
            throw(ArgumentError("start_turn must fit in Int64; got $(start_turn)"))
        end
    else
        throw(ArgumentError(
            "start_turn must be nothing or an integer; got $(repr(start_turn))"))
    end
    next_turn = try
        Base.Checked.checked_add(first_turn, Int64(nturns))
    catch error
        error isa OverflowError || rethrow()
        throw(ArgumentError(
            "turn window overflows Int64: start_turn=$(first_turn), turns=$(nturns)"))
    end
    return nturns, first_turn, next_turn
end

_runtime_or_existing(element::AbstractElementSpec) = compile_runtime(element)
_runtime_or_existing(entry::LineEntry) = compile_runtime(entry)
_runtime_or_existing(element) = element

struct PhysicsEntry{E}
    element::E
end

struct LineObserverEntry{O}
    observer::O
    hook_index::Int
end

struct LineActionEntry{A}
    action::A
    hook_index::Int
end

"""
    _HOOK_KINDS

The hook kinds a run carries, ONE table: each row names the kind, the in-line
entry type the compile walk builds for it (`_line_entry_or_nothing`,
src/tasks/BeamObservers.jl), the field holding the scheduled hook -- the same
name on the entry (`LineObserverEntry.observer` is the `ScheduledObserver`)
and on the wrapper (`ScheduledObserver.observer` is the observer) -- and the
`TrackingTask` field holding the kind's task-level hooks. Every check that
must see "every hook of the run" derives its cases from here
(`_run_scheduled_hooks`), so a kind cannot be covered at one placement and
missed at another: the unfireable-schedule warning read the task-level
observers alone, and a line-placed observer, a task action and a line action
whose schedule selected no turn of the window ran silently (2026-10-18
comprehensive audit, F-76). The suite pins the table against the module's
entry types (the structs carrying a `hook_index`).
"""
const _HOOK_KINDS = (
    (kind=:observer, entry=LineObserverEntry, field=:observer, task_field=:observers),
    (kind=:action, entry=LineActionEntry, field=:action, task_field=:actions),
)

function _runtime_entries(task::TrackingTask, rep=nothing)
    # The loss record is sized and placed by the representation, so a task
    # re-run on a different beam needs a different record and therefore a
    # recompiled line. Keying the cache on the record identity is what makes
    # that automatic rather than a footgun.
    record = _ensure_loss_record!(task, rep)
    # The tracked beam's factors (design S8): a line holding a strong beam in
    # the physics form compiles its kick and luminosity scales from them, so
    # they are part of THAT line's compile key -- a task re-run on another
    # beam recompiles -- and of no other line's: a scale-independent line does
    # not recompile when the beam changes, as a knob-independent line does not
    # when a knob moves (`experiences.md`).
    factors = _STRONG_BEAM_FACTORS[]
    scale_dependent = _has_derived_strong_beam(task.elements)
    # The reference context (API migration stage 6, ruling 42): a line holding
    # a physical-input cavity compiles its strength and reference pair from the
    # executing beam's reference, and since plan step 8 (the owner's answer 9)
    # every reference-declaring cavity is checked against it at compile (the
    # beam is the chain's entry link, `_chain_beam_link`), so that reference is
    # part of THAT line's compile key, as the strong-beam factors are, and of no
    # other line's.
    reference = _REFERENCE_CONTEXT[]
    reference_dependent = _has_reference_cavity(task.elements)
    cached = task.runtime_entries_cache[]
    if cached !== nothing
        entries, knob_dependent, kepoch, sepoch, crecord, _, cfactors, _, creference = cached
        # Knob-dependent lines recompile when the knob epoch has moved, and any
        # line recompiles when a spec parameter was mutated in place
        # (post-construction knob binding), so both kinds of change reach this
        # task at its next execute!.
        ((!knob_dependent || kepoch == knob_epoch()) && sepoch == _spec_epoch() &&
         crecord === record &&
         (!scale_dependent || isequal(_scale_factor_key(cfactors), _scale_factor_key(factors))) &&
         (!reference_dependent || isequal(creference, reference))) &&
            return _checked_beam_eltype(entries, rep)
    end
    _check_description_boundaries(task.description_boundaries)
    kepoch = knob_epoch()
    sepoch = _spec_epoch()
    # Every strong beam compiled under this scope appends the scale it
    # resolved; the vector travels with the compiled entries for the per-run
    # `:strong_beam_scale` receipt.
    scales = Any[]
    entries = Base.ScopedValues.with(_STRONG_BEAM_SCALE_LOG => scales) do
        _runtime_line_entries(task.elements)
    end
    # A ReferenceRamp sits last in the line, alone, on every turn, and beside
    # no state-bound feature (docs/theory/reference_ramp.md, section 3).
    _check_reference_ramp_placement(entries)
    # The three binding steps, in the one function both task kinds compile
    # through (`_bind_line_entries`; the strong-strong compile ran none of
    # them until the 2026-10-19 fix batch, unit R).
    entries, binding = _bind_line_entries(entries, task.elements, record)
    # The ramp's route (API migration stage 6, ruling 37), decided ONCE per
    # compile: a line whose only consumers of the ramp's knobs are ring
    # cavities in a prepared shape takes the prepared route, its cavities
    # rewrapped with their reference dependence; anything else keeps the
    # whole-line recompile route. `preparation` travels with the entries for
    # the loop and the `:reference_ramp` receipt (`_preparation`).
    entries, preparation = _bind_reference_dependence(entries, task.elements, _reference_ramp_of(entries),
                                                      binding.circumference)
    # Once per compilation, before any bind: one observer object placed twice
    # in the line is refused by its cause (F-89; the count moved here from the
    # per-execute! prepare walk, which the 2026-10-16 cost pin keeps
    # allocation-free).
    _refuse_repeated_line_observers(entries)
    # The binding travels with the compiled entries, so the per-run receipt
    # (`:tracking_line_binding`, R2) reads what this compile bound.
    task.runtime_entries_cache[] =
        (entries, _has_knob_parameters(task.elements), kepoch, sepoch, record, binding, factors, Tuple(scales),
         reference, preparation)
    empty!(task.plan_cache)
    # Once per compilation, over the RESOLVED line: equal table digests across
    # modulated elements (a SpectralNoise beside its offline twin, one spec
    # placed twice), which the constructor's spec-layer checks cannot see.
    _warn_resolved_duplicate_tables(((task.elements, _physics_line(entries), nothing),),
                                    task.reported_sharing)
    return _checked_beam_eltype(entries, rep)
end

"""
    _has_derived_strong_beam(elements::Tuple) -> Bool

Whether the task's line holds a strong beam whose scale is the physics form
(design S8) -- on the element, on its kernel, or through a placement override
of `charge` or `npart` -- so that the compiled line depends on the tracked
beam's factors and `_runtime_entries` keys its cache on them. Mirrors
`_has_knob_parameters`: entries, nested lines kept whole, bare specs.
"""
_has_derived_strong_beam(elements::Tuple) = any(_derives_strong_beam_scale, elements)
_derives_strong_beam_scale(x) = false

"""
    _has_reference_cavity(elements) -> Bool

Whether the line holds a cavity of a reference-declaring kind
(`_REFERENCE_CHAIN_KINDS`), so that its compile depends on the reference in
scope and the compile caches key on it: a physical-input cavity compiles its
strength and reference pair from that reference (API migration stage 6), and
every other one is checked against it (`_chain_beam_link`, plan step 8; until
then only the physical-input form keyed the cache, and a cached line tracked a
beam of another reference with no check). Mirrors `_has_derived_strong_beam`:
entries, nested lines kept whole, bare specs; a placement's overrides cannot
change its kind, so the entry's own spec is read.
"""
_has_reference_cavity(elements::Union{Tuple,AbstractVector}) = any(_is_reference_cavity_entry, elements)
_is_reference_cavity_entry(x) = false
_is_reference_cavity_entry(::ElementSpec{K}) where {K} = K in _REFERENCE_CHAIN_KINDS
_is_reference_cavity_entry(line::ElementSpec{:line}) = any(_is_reference_cavity_entry, line_entries(line))
_is_reference_cavity_entry(entry::LineEntry) = _is_reference_cavity_entry(getfield(entry, :spec))
_derives_strong_beam_scale(entry::LineEntry) =
    _derives_strong_beam_scale(getfield(entry, :spec)) ||
    any(k -> k === :charge || k === :npart, keys(getfield(entry, :overrides)))
_derives_strong_beam_scale(line::ElementSpec{:line}) =
    any(_derives_strong_beam_scale, line_entries(line))
function _derives_strong_beam_scale(spec::ElementSpec{K}) where {K}
    (K === :gaussian_strong_beam || K === :thin_strong_beam) || return false
    _strong_beam_scale_form(spec) === :physics && return true
    kernel = getparam(spec, :thin, nothing)
    return kernel isa ElementSpec && _strong_beam_scale_form(kernel) === :physics
end

"""
    _STRONG_BEAM_PROBE_FACTORS

The tracked-beam factors the metadata and parameter-effectiveness probes
compile a physics-form strong beam with, since those probes hold no beam: a
275 GeV proton bunch of 1e11 (`charge` 1, `r0 = RE * ME0 / mc2`, `mc2` the
proton rest energy, `E0` 275 GeV, `npart` given, a reference, one
macroparticle, the CPU backend). Read by `_element_metadata_probe` for the
two strong beam kinds alone, so the effectiveness contract can prove that
`charge` and `npart` reach the map through the derived kick (design S8); a
user's compile never sees it: a physics-form spec compiled with no beam in
scope is refused by name.
"""
const _STRONG_BEAM_PROBE_FACTORS = (charge=1.0, r0=RE * ME0 / PMASS_EV, mc2=PMASS_EV, E0=275.0e9, npart=1.0e11,
                                    npart_given=true, reference_spelling=:reference, n_macro=1,
                                    backend=CPUThreadsBackend, E0_current=275.0e9)

# The probes' entry for the strong beams: a spec in the physics form compiles
# under the fixed probe factors, every other spec as every kind does.
function _element_metadata_probe(spec::Union{ElementSpec{:gaussian_strong_beam},ElementSpec{:thin_strong_beam}},
                                 coordinates)
    _derives_strong_beam_scale(spec) || return collect(compile_runtime(spec)(coordinates...))
    return Base.ScopedValues.with(_STRONG_BEAM_FACTORS => _STRONG_BEAM_PROBE_FACTORS) do
        collect(compile_runtime(spec)(coordinates...))
    end
end

# The beam's element type meets the compiled line HERE and nowhere earlier:
# `compile_runtime` sees a spec alone, so the check runs on every call with a
# representation, cached entries included (a task re-run on a beam of another
# type is a new mismatch), and never on the bare `_runtime_entries(task)`.
_checked_beam_eltype(entries::Tuple, ::Nothing) = entries
function _checked_beam_eltype(entries::Tuple, rep)
    B = eltype(first(coordinate_arrays(rep)))
    line = _physics_line(entries)
    _check_beam_eltype(line, B)
    # The draw preflight (plan step 9 part (c), the owner's answer 4): a drawing
    # element on a beam type the counter RNG cannot draw, refused here, at every
    # execute! and every recompile, before the artifact is prepared, an action
    # runs or an element tracks (`_refuse_undrawable_counter_draws`).
    _refuse_undrawable_counter_draws(line, B, "the TrackingTask")
    return entries
end

"""
    _check_beam_eltype(elem, B::Type)

Walk a compiled runtime line (tuples, the three wrappers, `CompositeLine`) and
refuse, by name, every element whose `_required_beam_eltype`
(`src/track/Track.jl`, the runtime's numeric type parameter) is a type other
than the beam's element type `B`. Every kind answers a type, the marker
included since fix I (2026-10-17; it carries its type as a bare parameter), so
only an object that is not a runtime element answers `nothing` and passes.
Called by `_runtime_entries` for a
`TrackingTask` and by `_check_strong_strong_beam_eltype` for each
strong-strong line, before any turn runs and before the stored turn advances.
The message names the element's runtime type, the beam's type, the element's
type and the remedy (the typed forms of the kinds that compile to it, derived
from the registry), and is built on the host (no kernel reaches it). One
precision rule for every kind, owner decision 2026-10-16 (fix H of the
crab-cavity noise neighbour audit; fix D had put the two modulated cavities
and the radiation element behind it): before it a Float32 beam through a
Float64 element narrowed every coordinate on the CPU for every kind and
failed at CUDA device compile with an `InvalidIRError` for twelve.
"""
_check_beam_eltype(elem, ::Type{B}) where {B} =
    _refuse_beam_eltype(elem, _required_beam_eltype(elem), B)
_check_beam_eltype(elems::Tuple, ::Type{B}) where {B} =
    _foreach_unrolled(e -> _check_beam_eltype(e, B), elems)
# The wrapper's NOMINAL element: `inner` is rebuilt from `base` every turn by
# `realize`, with exactly the type of `base`, so the two agree.
_check_beam_eltype(w::TurnModulated, ::Type{B}) where {B} =
    _check_beam_eltype(w.base, B)
_check_beam_eltype(elem::Union{MisalignedElement,RefTilted}, ::Type{B}) where {B} =
    _check_beam_eltype(elem.inner, B)
_check_beam_eltype(elem::CompositeLine, ::Type{B}) where {B} =
    _check_beam_eltype(elem.ops, B)

_refuse_beam_eltype(elem, ::Nothing, ::Type{B}) where {B} = nothing
function _refuse_beam_eltype(elem, ::Type{T}, ::Type{B}) where {T,B}
    T === B && return nothing
    throw(ArgumentError(
        "$(nameof(typeof(elem))): the beam's coordinates are $(B) but the element " *
        "compiled in $(T). One precision rule for every element kind (owner " *
        "decision 2026-10-16): a beam whose element type differs from an element's " *
        "is refused at compile rather than tracked, because the two precisions " *
        "would mix silently -- a narrower beam has every coordinate narrowed on " *
        "store (and the kinds whose kernels branch on a runtime flag fail CUDA " *
        "device compile), a wider beam lets the element's $(T) parameters set the " *
        "precision of its kick. Remedy: $(_beam_eltype_remedy(elem, B))."))
end

"""
    _ensure_loss_record!(record_ref, owner, elements, rep, want_slots) -> LossRecord or nothing

Allocate a line's loss record on first use, or return the existing one: the
ONE allocation both task kinds share (2026-10-19 fix batch, unit R). A
`TrackingTask` holds one record and calls this with its own refs; a
`StrongStrongTask` holds one per beam and calls it per line
(`_ensure_loss_record!(task, which, rep)`, src/tasks/strongstrong/interface.jl).
`owner` is set to the representation's storage whenever a representation is
handed in, with or without an aperture in the line, so a task can tell
afterwards which beam a representation was (the strong-strong
`loss_summary(rep, task)` reads it); it decides nothing else here.

Reallocated when the representation changes shape or backend, because the
per-particle slots are indexed by particle and live on the beam's device.
`want_slots`: per-particle slots feed the artifact's /losses rows; without an
artifact only the per-aperture counters are kept.
"""
function _ensure_loss_record!(record_ref::Base.RefValue{Any}, owner::Base.RefValue{Any},
                              elements::Tuple, rep, want_slots::Bool;
                              match_names::Bool=false)
    rep === nothing && return record_ref[]
    storage = first(coordinate_arrays(rep))
    specs = _aperture_specs(elements)
    if isempty(specs)
        owner[] = _coordinate_storage_owner(storage)
        return nothing
    end
    names = match_names ? _loss_record_aperture_names(specs) : nothing
    existing = record_ref[]
    if existing !== nothing
        # Identity first: everything below only establishes that the record has
        # the right SHAPE for this rep, which a different beam of the same size
        # and backend also has. Reusing on shape alone made a second beam
        # inherit the first's cumulative counters, so a pristine beam reported
        # dead=0, logged=1, unattributed=-1 and warned that "particles were lost
        # with no aperture responsible" (U15-5). Counts are cumulative across
        # turns of the SAME beam, which is what stepping one turn at a time
        # needs, so the discriminator has to be the beam, not the counts.
        # The owner key is the beam's STORAGE, its first coordinate array,
        # not the `Phase6DRep` itself: the rep is immutable, so a `WeakRef`
        # to it referenced a box nothing else held and was cleared at the
        # first GC, after which the next execute! reallocated the record
        # (cumulative counts zeroed, the earlier losses reported unattributed
        # with a warning) and recompiled the line, re-synthesising every
        # spectral table under the then-current seed (2026-10-16 neighbour
        # audit, S5-1). Immutable array views have the same boxing issue;
        # `_coordinate_storage_owner` retains those wrappers deliberately.
        fits = owner[].value === storage &&
               length(loss_counts(existing)) == length(specs) &&
               _loss_record_matches_rep(existing, rep) &&
               (!match_names || aperture_names(existing) == names) &&
               (existing.slots === nothing) == !want_slots &&
               (existing.slots === nothing || size(existing.slots, 2) == length(rep))
        fits && return existing
    end
    names === nothing && (names = _loss_record_aperture_names(specs))
    record = LossRecord(names, length(rep), rep; log=want_slots)
    record_ref[] = record
    owner[] = _coordinate_storage_owner(storage)
    return record
end

function _loss_record_aperture_names(specs)
    return [let name = String(getparam(spec, :name, ""))
                isempty(name) ? "aperture_$(i)" : name
            end for (i, spec) in enumerate(specs)]
end

_ensure_loss_record!(task::TrackingTask, rep) =
    _ensure_loss_record!(task.loss_record, task.loss_owner, task.elements, rep,
                         task.artifact !== nothing;
                         match_names=task.phase_space_reset[] !== nothing)

"""
    _bind_line_entries(entries::Tuple, elements, record) -> (entries, binding)

The three binding steps every task compile performs on a compiled line, in
one place for both task kinds: attach the loss `record` to every aperture
(`_bind_apertures`), bind the survey to every cavity (`_bind_survey`: each
cavity's `ds_turn`, a harmon cavity's frequency, against the arc length of
THESE `elements`) and validate the declared reference chain
(`_validate_reference_chain`). `_runtime_entries` calls it for a
`TrackingTask`; `_split_strong_strong_line` calls it per line for a
`StrongStrongTask`, which until the 2026-10-19 fix batch (unit R;
comprehensive audit 2026-10-18, F-4) compiled its lines through
`_append_runtime_line!` alone and ran none of the three -- a ThinRFCavity
there tracked `ds_turn = NaN` (max|dz| 0.1986 at sigma_z 1e-2 against the
same line through a TrackingTask), the two-E0 lattice was accepted, an
aperture killed with no record.

`binding` says what was bound, for the receipts and the reports: the number
of aperture specs in the line and whether a record was attached to them
(`record === nothing` leaves them kill-only, as a bare compile does) and
whether that record keeps per-particle rows, the number of ring and
accelerating cavities surveyed and the circumference the survey wrapped
them around -- the total arc length of `elements`, which for a strong-strong
line is that line's own (its collision markers have no length).
"""
function _bind_line_entries(entries::Tuple, elements, record)
    # A recording aperture behind a runtime object of unknown length: refused
    # by name before anything binds or runs (plan step 9 part (c), the owner's
    # answer 3; `_refuse_unknown_arc`). The cavity twin is in `_bind_survey`.
    _check_recording_aperture_arcs(entries, elements, record)
    entries = _bind_apertures(entries, record)
    entries, survey = _bind_survey(entries, elements)
    entries = _bind_accelerating_chain(entries, elements, survey.circumference)
    _validate_reference_chain(entries, elements)
    binding = (apertures=length(_aperture_specs(_element_tuple(elements))),
               loss_record=record !== nothing,
               loss_rows=record !== nothing && record.slots !== nothing,
               rf_cavities=survey.rf_cavities,
               accelerating_cavities=survey.accelerating_cavities,
               circumference=survey.circumference,
               collision_markers=_collision_marker_count(elements))
    return entries, binding
end

"""
    _collision_marker_count(elements) -> Int

How many `StrongStrongCollision` markers the elements hold (R2, 2026-11-26):
bare in a tuple or vector, placed through a line (a `LineEntry` whose spec is
the marker) or inside a line kept whole, nested lines descended -- the inert
members the single-beam compile skipped, for the binding receipt's
`collision_markers`; for a strong-strong line, the markers it was cut at (a
marker the cut cannot see is refused at the task's construction,
`_refuse_hidden_collision_markers`). The length of `_collision_marker_sites`,
the one walk.
"""
_collision_marker_count(elements) = length(_collision_marker_sites(elements))

"""
    _collision_marker_sites(elements) -> Vector{Tuple{Any,String}}

Every `StrongStrongCollision` marker the elements hold, with its placement
path: bare in a tuple or vector, placed through a line (a `LineEntry` whose
spec is the marker) or inside a line kept whole, nested lines descended. A
marker is what the single-beam compile skips as inert
(`_inert_in_single_beam`); the path is the marker's placement path joined
below the enclosing placements' (`""` for a bare marker in a tuple). The one
walk `_collision_marker_count` counts and the strong-strong hidden-marker
refusal names (plan step 9 (c), the owner's answer 5).
"""
_collision_marker_sites(elements) =
    _collect_collision_marker_sites!(Tuple{Any,String}[], elements, Tuple{String,Int}[])
_collect_collision_marker_sites!(out, elements::Union{Tuple,AbstractVector}, at) =
    (foreach(e -> _collect_collision_marker_sites!(out, e, at), elements); out)
function _collect_collision_marker_sites!(out, entry::LineEntry, at)
    path = _join_placement_path(at, getfield(entry, :path))
    spec = getfield(entry, :spec)
    spec isa ElementSpec{:line} || return _collect_collision_marker_sites!(out, spec, path)
    foreach(e -> _collect_collision_marker_sites!(out, e, path), line_entries(spec))
    return out
end
# A bare line (in a tuple or a vector, or given as the elements): its
# placements' paths begin with its own name.
_collect_collision_marker_sites!(out, line::ElementSpec{:line}, at) =
    (foreach(e -> _collect_collision_marker_sites!(out, e, at), line_entries(line)); out)
_collect_collision_marker_sites!(out, x, at) =
    (_inert_in_single_beam(x) && push!(out, (x, _render_entry_path(at))); out)

"""
    _check_recording_aperture_arcs(entries, elements, record)

A recording aperture -- one whose loss rows the run artifact writes, with its
arc position as `/losses` `aperture_s` (a `record` keeping per-particle slots,
the line holding no `PhaseSpaceReset`, whose runs write no `/losses`) -- at an
arc position the walk cannot know, behind a runtime object with no length, is
refused by name (`_refuse_unknown_arc`; plan step 9 part (c), the owner's
answer 3 of 2026-12-09). A kill-only aperture (no record, or counters only,
`aperture_s` unwritten) is not position-dependent and is not refused.
"""
function _check_recording_aperture_arcs(entries::Tuple, elements, record)
    (record === nothing || record.slots === nothing) && return nothing
    _has_phase_space_reset(entries) && return nothing
    positions = _aperture_s_positions(elements)
    i = findfirst(isnan, positions)
    i === nothing && return nothing
    _refuse_unknown_arc(elements,
        "its `aperture_s` in the artifact's /losses group (the arc position of the aperture its loss rows name)",
        "the recording aperture $(repr(aperture_names(record)[i]))")
end

_bind_apertures(entries::Tuple, ::Nothing) = entries

function _bind_apertures(entries::Tuple, record)
    id = Ref(0)
    bound = _map_tuple_bounded(entry -> _bind_aperture_entry(entry, record, id), entries)
    # `counts` was sized by `_aperture_specs` over the user's element structure;
    # the ids were just assigned over the compiled runtime line. If the two
    # walkers ever disagree again on what a container is, fail here on the
    # host, loudly -- the alternative is an unchecked `counts[id]` write past
    # the end of the vector inside the tracking kernel (audit part 7, T3).
    # What still reaches this: a runtime aperture or container handed to the
    # task directly rather than as a spec (the spec walk cannot see it), or a
    # container type one walk descends and the other does not.
    id[] == length(record.counts) || error(
        "loss record sized for $(length(record.counts)) apertures but the " *
        "compiled line contains $(id[]); an element container is being walked " *
        "by _append_runtime_line! and _aperture_rebind but not by " *
        "_aperture_specs -- a runtime element handed to the task directly " *
        "instead of its spec, or a container type the spec walk does not " *
        "descend. Hand the task specs, or teach both walks the container.")
    return bound
end

_bind_aperture_entry(entry::PhysicsEntry, record, id) =
    PhysicsEntry(_aperture_rebind(entry.element, record, id))
_bind_aperture_entry(entry, record, id) = entry

# The aperture rebind walk, the binder's twin of `_survey_rebind`. An aperture
# compiled with a placement parameter sits inside a frame wrapper (`x_offset`
# -> `MisalignedElement`, `ref_tilt` -> `RefTilted`), and one inside a line
# that compiles whole sits inside a `CompositeLine`; until 2026-10-18 the
# binder matched `PhysicsEntry{<:Aperture}` only, so every wrapped aperture
# fell to the identity fallback while `_aperture_specs` had counted its spec:
# `execute!` on `(Drift, ApertureSpec(...; x_offset=1e-4), Drift)` was refused
# by the count check above with the two-walker message, and an aperture inside
# a `BeamLine` placed in the task tuple was sized out of the record and killed
# unattributed (U2-5, the turn-modulation audit's unit 2; measured 129 of 200
# attributed to "A" without the offset, refused with it). Walks the four
# containers the other wrapper walks do, in op order, so the ids follow
# lattice order through any nesting. `TurnModulated` wraps cavities and holds
# no aperture today; its method keeps the walk structural and, like
# `_survey_rebind`, rebinds the NOMINAL element once and restarts the wrapper
# from it.
_aperture_rebind(op, record, id) = op
_aperture_rebind(op::Aperture, record, id) = _attach_loss_record(op, record, id[] += 1)
_aperture_rebind(op::CompositeLine, record, id) =
    CompositeLine(_map_tuple_bounded(o -> _aperture_rebind(o, record, id), op.ops))
_aperture_rebind(op::MisalignedElement, record, id) =
    MisalignedElement(_aperture_rebind(op.inner, record, id), op.qin, op.oin, op.qout, op.oout)
_aperture_rebind(op::RefTilted, record, id) =
    RefTilted(_aperture_rebind(op.inner, record, id), op.c, op.s)
function _aperture_rebind(op::TurnModulated, record, id)
    base = _aperture_rebind(op.base, record, id)
    return TurnModulated(base, base, op.rule, op.dependence)
end

"""
    _bind_survey(entries::Tuple, elements) -> (entries, survey)

Bind survey values to every runtime cavity in the compiled line
(docs/design/survey_and_reference_channel.md), and return beside the bound
entries what was surveyed: `(rf_cavities, accelerating_cavities,
circumference)`, the circumference being the total arc length of `elements`
that `ds_turn` wraps around (read by `_bind_line_entries` for the receipts).

The spec-side walk (`_collect_spec_s!`, the same traversal the aperture arc
positions use) yields each cavity's kick position `s_entry + L/2` and the
line's total arc length; the difference form `ds_turn` — arc from the
previous kick, wrapping the turn — is what the slip-corrected kick consumes,
so no `turn·C`-sized number is ever formed. The runtime side is always visited
to detect runtime-only cavities, including when the source-side count is zero.

A runtime object in `elements` advances the walk by its own length
(`_runtime_arc_length`, plan step 9 part (c)); one with no length makes a
cavity's `ds_turn` unknown, and the cavity is refused by name
(`_refuse_unknown_arc`) before anything binds.

The count check mirrors `_bind_apertures`. Both sides descend a line that
compiles whole (the spec walk since 2026-10-18, U2-5; until then it stopped
at a kept-whole line and a cavity inside one was refused here), so what the
check still catches is a runtime cavity or container handed to the task
directly, which the spec walk cannot see — refused loudly here rather than
silently left at the s = 0 boundary.
"""
function _bind_survey(entries::Tuple, elements)
    pairs = Tuple{Float64,Float64,Any}[]
    acc = Ref(0.0)
    _collect_spec_s!(pairs, elements, acc, Val(:thin_rf_cavity))
    total = acc[]
    kicks = [p[1] + p[2] / 2 for p in pairs]
    n = length(kicks)
    # No early return on n == 0: the rebind must still walk the runtime side,
    # because a cavity handed to the task as a runtime object is found there
    # and nowhere else -- with an early return it would silently keep the
    # s = 0 boundary, which is the exact silence this count check exists to
    # refuse.
    ds = similar(kicks)
    for i in 2:n
        ds[i] = kicks[i] - kicks[i-1]
    end
    n > 0 && (ds[1] = total - kicks[n] + kicks[1])
    ents = [p[3] for p in pairs]
    # A cavity whose `ds_turn` the walk cannot know -- a runtime object with no
    # length ahead of it, or anywhere in the line for the first cavity, whose
    # share wraps the turn through the circumference -- is refused by name
    # before anything binds or runs (plan step 9 part (c), the owner's answer
    # 3 of 2026-12-09; `_refuse_unknown_arc`). Until then a compiled drift
    # advanced nothing here and the cavity took a short `ds_turn`, silently.
    let i = findfirst(isnan, ds)
        i === nothing || _refuse_unknown_arc(elements,
            "its `ds_turn` (the arc from the previous cavity's kick, wrapping the turn, which its " *
            "slip-corrected kick reads) and the circumference a harmon cavity resolves against",
            "the ThinRFCavitySpec " * _survey_cavity_label(ents[i], i))
    end
    accs = Tuple{Float64,Float64,Any}[]
    _collect_spec_s!(accs, elements, Ref(0.0), Val(:thin_accelerating_cavity))
    id = Ref(0)
    acc_id = Ref(0)
    bound = _map_tuple_bounded(entry -> _bind_survey_entry(entry, kicks, ds, ents, total, id,
                                            acc_id),
                entries)
    id[] == n || error(
        "the survey walk found $(n) thin_rf_cavity spec(s) but the compiled " *
        "line contains $(id[]); a cavity reached the compiled line without its " *
        "spec being walked -- a runtime cavity or container handed to the task " *
        "directly instead of its spec, or a container type the spec walk does " *
        "not descend. Hand the task specs, or teach both walks the container.")
    # The same tripwire for the accelerating kind: the chain validation and
    # the single-pass refusal both walk SPECS, so an accelerating cavity the
    # spec walk cannot see would evade both and run multi-turn against a
    # stale reference, silently (2026-08-14 neighbour audit -- the rf-kind
    # check above existed, its sibling did not).
    acc_id[] == length(accs) || error(
        "the survey walk found $(length(accs)) thin_accelerating_cavity " *
        "spec(s) but the compiled line contains $(acc_id[]); an accelerating " *
        "cavity reached the compiled line without its spec being walked -- a " *
        "runtime cavity or container handed to the task directly instead of " *
        "its spec, or a container type the spec walk does not descend -- where " *
        "the reference-chain validation and the single-pass refusal cannot see " *
        "it. Hand the task specs, or teach both walks the container.")
    return bound, (rf_cavities=n, accelerating_cavities=length(accs), circumference=total)
end

# A surveyed cavity as a refusal names it: its spec's `name`, else its ordinal
# among the line's thin ring cavities.
function _survey_cavity_label(ent, i::Integer)
    nm = getparam(_event_spec(ent), :name, "")
    return nm isa AbstractString && !isempty(nm) ? repr(String(nm)) : "number $(i) of the line"
end

_bind_survey_entry(entry::PhysicsEntry, kicks, ds, ents, total, id, acc_id) =
    PhysicsEntry(_survey_rebind(entry.element, kicks, ds, ents, total, id,
                                acc_id))
_bind_survey_entry(entry, kicks, ds, ents, total, id, acc_id) = entry

_survey_rebind(op, kicks, ds, ents, total, id, acc_id) = op
_survey_rebind(op::ThinAcceleratingCavity, kicks, ds, ents, total, id, acc_id) =
    (acc_id[] += 1; op)
function _survey_rebind(op::ThinRFCavity, kicks, ds, ents, total, id, acc_id)
    i = (id[] += 1)
    # Out of range: more compiled cavities than surveyed specs. Return the op
    # unbound; the caller's count check reports the mismatch with its cause.
    i <= length(kicks) || return op
    k = op.k
    if isnan(k)
        # A harmon cavity: the frequency resolves HERE, against the walked
        # total arc length -- "the line knows C" (theory note Sec. 6, harmon).
        # f = h*beta0*c/C, so k = 2pi*f/c = 2pi*h*beta0/C.
        h = getparam(ents[i], :harmon, nothing)
        h === nothing && throw(ArgumentError(
            "cavity $(i) compiled with no frequency and declares no harmon; " *
            "the spec constructor should have refused this"))
        total > 0 || throw(ArgumentError(
            "ThinRFCavitySpec(harmon=$(h)) needs a line with nonzero arc " *
            "length to resolve its frequency; this line's total is $(total)"))
        k = 2 * pi * h * op.beta0 / total
    end
    return _attach_survey(op, ds[i], k)
end
_survey_rebind(op::CompositeLine, kicks, ds, ents, total, id, acc_id) =
    CompositeLine(_map_tuple_bounded(o -> _survey_rebind(o, kicks, ds, ents, total, id, acc_id),
                      op.ops))
_survey_rebind(op::MisalignedElement, kicks, ds, ents, total, id, acc_id) =
    MisalignedElement(_survey_rebind(op.inner, kicks, ds, ents, total, id, acc_id),
                      op.qin, op.oin, op.qout, op.oout)
_survey_rebind(op::RefTilted, kicks, ds, ents, total, id, acc_id) =
    RefTilted(_survey_rebind(op.inner, kicks, ds, ents, total, id, acc_id),
              op.c, op.s)
# Binding walks the NOMINAL cavity once and starts the rebound wrapper over
# from it (`inner === base`), whatever `inner` it was handed. Through a task
# every wrapper arrives freshly compiled (`inner === base`, no turn has run);
# a pre-updated wrapper (`inner !== base`) can only arrive by hand, and the
# next `update` realises `inner` from `base` and the rule again, so the stale
# realised cavity is dropped rather than walked: walking it separately
# advanced the cavity counter twice for one element and bound `inner` to the
# NEXT cavity's `ds` (2026-10-13 neighbour audit, U2-1).
function _survey_rebind(op::TurnModulated, kicks, ds, ents, total, id, acc_id)
    base = _survey_rebind(op.base, kicks, ds, ents, total, id, acc_id)
    return TurnModulated(base, base, op.rule, op.dependence)
end

"""
    _bind_accelerating_chain(entries::Tuple, elements, circumference) -> entries

The ordered reference walk of a single-pass line, compiled ONCE (API migration
stage 6; the design's "a downstream operation uses the preceding exit
reference"): a physical-input cavity of EITHER kind (`voltage` alone, compiled
from the reference in scope -- the executing beam's ENTRY reference) that sits
downstream of an accelerating cavity is re-prepared from the chain's local
reference there, the last accelerating cavity's exit derived in `Float64` from
the compiled values as the chain validator and the executor's transition
derive it (`_accelerating_exit_pair`, `E0 = gamma1 mc2` under the beam's
species): a ring cavity through its own `_prepare_nominal`
(src/elements/rf_cavity.jl), an accelerating cavity through its own runtime
constructor under that reference in scope (the compile's inner step, so the
re-prepared cavity is bit for bit the one declared there; review lead R6-4 of
the stage-6 review found it left at the entry reference and refused), its exit
then advancing the chain. So each strength and reference pair is the local
reference's and the chain validator that follows sees a composed chain. A
line without an accelerating cavity, or without a physical-input cavity after
one, returns unchanged (the common case costs the spec walk). Knob-built and
strength-built cavities declare their own reference and are validated, never
rewritten. Both task kinds compile through here (`_bind_line_entries`).
"""
function _bind_accelerating_chain(entries::Tuple, elements, circumference)
    events = Tuple{Float64,Float64,Any}[]
    _collect_spec_s!(events, elements, Ref(0.0), Val((:thin_rf_cavity, :thin_accelerating_cavity)))
    any(e -> kind(_event_spec(e[3])) === :thin_accelerating_cavity, events) || return entries
    _refuse_ptc_physical_input_downstream(elements)
    compiled = Any[]
    _foreach_unrolled(entry -> _collect_compiled_cavities!(compiled, entry), entries)
    # A count mismatch is the two-walker divergence the chain validator
    # reports by name right after this step; nothing is rewritten here.
    length(compiled) == length(events) || return entries
    context = _REFERENCE_CONTEXT[]
    replacements = Any[nothing for _ in events]
    running = nothing
    for (i, (_, _, ent)) in enumerate(events)
        op = compiled[i]
        spec = _event_spec(ent)
        if op isa ThinAcceleratingCavity
            # Without a numeric reference in scope no physical-input cavity
            # compiled (the compile refused it by name), so there is nothing
            # downstream to re-prepare.
            context isa ReferenceParticle{Float64} || continue
            acc = op
            if running !== nothing && _takes_reference_context(spec)
                # A physical-input accelerating cavity downstream of another:
                # rebuilt by its runtime constructor with the chain's local
                # reference in scope (the inner step of `compile_runtime`; the
                # frame wrappers around it are kept by `_chain_rebind`), so it
                # is the cavity declared at that reference, bit for bit. The
                # closure captures `spec` and `method`, each assigned once
                # (a twice-assigned capture is a `Core.Box`, the suite's sweep).
                method = op.method
                acc = Base.ScopedValues.with(_REFERENCE_CONTEXT => running) do
                    ThinAcceleratingCavity(resolve_knobs(spec), method)
                end
                replacements[i] = acc
            end
            _, g1 = _accelerating_exit_pair(Float64(acc.strength), Float64(acc.phase), Float64(acc.beta0),
                                            Float64(acc.gamma0))
            running = ReferenceParticle(; charge=context.charge, mc2=context.mc2, E0=g1 * context.mc2)
        elseif running !== nothing && _takes_reference_context(spec)
            payload = _rf_reference_dependence(spec, running.charge, running.mc2, circumference, nothing)
            replacements[i] = _prepare_nominal(op, payload, running, 0)
        end
    end
    all(r -> r === nothing, replacements) && return entries
    id = Ref(0)
    return _map_tuple_bounded(entry -> _chain_rebind_entry(entry, replacements, id), entries)
end

# A PTC finite-length cavity in the physical-input form (no `gamma0`; plan step
# 5b, the owner's answer 4 of 2026-12-06) compiles against the reference in
# scope, the executing beam's ENTRY reference; downstream of an accelerating
# cavity that is not the local reference, and the ordered walk above
# re-prepares the thin cavities alone: refused by name, with the spelling that
# declares the local reference.
function _refuse_ptc_physical_input_downstream(elements)
    events = Tuple{Float64,Float64,Any}[]
    _collect_spec_s!(events, elements, Ref(0.0), Val((:thin_accelerating_cavity, _PTC_REFERENCE_KINDS...)))
    accelerated = false
    for (s, _, ent) in events
        spec = _event_spec(ent)
        if kind(spec) === :thin_accelerating_cavity
            accelerated = true
        elseif accelerated && _takes_reference_context(spec)
            ctor = _ptc_cavity_constructor(kind(spec))
            throw(ArgumentError(
                "the $(ctor) at s = $(s) m is the physical-input form (no `gamma0`, no `e0` and no `reference`) " *
                "downstream of a ThinAcceleratingCavitySpec: it compiles against the executing beam's ENTRY " *
                "reference, not the chain's local reference there, and the ordered walk that re-prepares a " *
                "physical-input cavity downstream of an accelerating cavity covers the thin cavities alone. " *
                "Give it the local reference: $(ctor)(...; gamma0 = <the local Lorentz factor>), or " *
                "$(ctor)(...; reference = ReferenceParticle(; charge, mc2, E0 = <the local energy>)) (beside its " *
                "strength, or its voltage on the voltage route)."))
        end
    end
    return nothing
end

# The spec behind a cavity event of `_collect_spec_s!`: a placement's merged
# spec, or the spec itself.
_event_spec(entry::LineEntry) = _effective_spec(entry)
_event_spec(spec) = spec

# The chain rebind walk, the twin of `_survey_rebind` over BOTH cavity kinds
# in the order `_collect_compiled_cavities!` lists them: a replaced cavity is
# swapped in at its position (a wrapper restarts from the new nominal), every
# other op is carried.
_chain_rebind_entry(entry::PhysicsEntry, replacements, id) =
    PhysicsEntry(_chain_rebind(entry.element, replacements, id))
_chain_rebind_entry(entry, replacements, id) = entry
_chain_rebind(op, replacements, id) = op
function _chain_rebind(op::Union{ThinRFCavity,ThinAcceleratingCavity}, replacements, id)
    i = (id[] += 1)
    i <= length(replacements) || return op
    r = replacements[i]
    return r === nothing ? op : r
end
_chain_rebind(op::CompositeLine, replacements, id) =
    CompositeLine(_map_tuple_bounded(o -> _chain_rebind(o, replacements, id), op.ops))
_chain_rebind(op::MisalignedElement, replacements, id) =
    MisalignedElement(_chain_rebind(op.inner, replacements, id), op.qin, op.oin, op.qout, op.oout)
_chain_rebind(op::RefTilted, replacements, id) =
    RefTilted(_chain_rebind(op.inner, replacements, id), op.c, op.s)
function _chain_rebind(op::TurnModulated, replacements, id)
    base = _chain_rebind(op.base, replacements, id)
    return TurnModulated(base, base, op.rule, op.dependence)
end

"""
    _REFERENCE_CHAIN_KINDS

The element kinds whose spec declares a reference, derived from the registry
at include time: a registered kind whose stored reference keys
(`_class_form_reference_keys`, the keys `reference = ReferenceParticle(...)`
stands for) hold `gamma0` (today the thin ring and accelerating cavities and
the PTC finite-length `:rf_cavity` and `:crab_cavity`). The reference-chain
validator walks them all (`_validate_reference_chain`) and the ramp's run
check covers every one of them that does not change the reference (the thin
ring cavity by its routes, `_PTC_REFERENCE_KINDS` by their `gamma0`,
src/tasks/ReferenceRamp.jl). Until plan step 6
both walked a hand-written pair of thin kinds, so a PTC cavity declaring a
`gamma0` the chain did not reach was accepted where its thin twin was refused
(plan step 5b's review, leads R1-4 and R1-5; the owner's answer 7 of
2026-12-07). The suite's tripwire ("Reference chain: every kind that declares a
reference is walked ...", test/suite/reference_preparation.jl) compares it with
the kinds whose schema declares `gamma0` and probes each.
"""
const _REFERENCE_CHAIN_KINDS = Tuple(sort!([k for k in keys(ELEMENT_META_BY_KIND)
                                            if :gamma0 in _class_form_reference_keys(Val(k))]; by=string))
# The thin kinds of `_REFERENCE_CHAIN_KINDS`, whose numbers the chain reads off the compiled op
# (`_collect_compiled_cavities!`) and the ramp's check by their routes; the others (`_PTC_REFERENCE_KINDS`, today
# the PTC finite-length `:rf_cavity` and `:crab_cavity`) are read from their specs' `gamma0`, by the chain, the
# ramp's run check (src/tasks/ReferenceRamp.jl) and the physical-input refusal downstream of an accelerating
# cavity (`_refuse_ptc_physical_input_downstream`).
_is_thin_reference_cavity(k::Symbol) = k === :thin_rf_cavity || k === :thin_accelerating_cavity
const _PTC_REFERENCE_KINDS = Tuple(k for k in _REFERENCE_CHAIN_KINDS if !_is_thin_reference_cavity(k))

"""
Validate the declared reference-energy chain of a line's accelerating
cavities (docs/theory/rf_cavity_and_reference_energy.md, Scope B).

An accelerating cavity carries no energy — only its declared entry pair and
dimensionless strength, from which its exit pair is DERIVED
(`_accelerating_exit_pair`, the same function the runtime compile uses, so
the check and the map cannot disagree). This pass walks the specs in line
order for the positions and the COMPILED cavities for the numbers (API
migration stage 6: the voltage route stores physical inputs and a knob-built
reference resolves at compile, so the declared pair is read off the compiled
element, `beta0`, `gamma0`, `strength` and `phase` as the kick uses them; until
then the walk read the specs and refused a knob expression with the eager
conversion error, todo row 31) and refuses a lattice whose declarations do not
compose: cavity `i+1`'s entry `γ₀` must be cavity `i`'s derived exit `γ₁` to
within 1e-10 relative plus four units of roundoff of the less precise of the
two cavities' types (`eps(Float32)` for an all-Float32 linac, whose entry
`γ₀` is rounded to Float32: a fixed 1e-10 was the rounding lottery decision 4
of 2026-12-05 removed at construction; the API cleanup's neighbour review,
lead R2-4). The PTC finite-length cavities (`:rf_cavity`, `:crab_cavity`) are
links of the same chain since plan step 6 (the owner's answer 7: every kind of
`_REFERENCE_CHAIN_KINDS`): ring cavities, which must match the local reference;
their compiled op keeps `beta0` alone, ill-conditioned for `gamma0` near the
speed of light, so their `gamma0` is read from the spec (its knob resolved
without a receipt) or, for the physical-input form, from the reference in scope
it compiled against, in `Float64`, the type's `eps` its rounding. Nothing is assigned — the line validates
what the elements declare, which is the energy half of the survey channel in
the ownership the design note chose (declare-and-check, not store-and-repair).
The two walks are matched one to one: the survey bind just counted both kinds
on both sides, so a mismatch here is the two-walker divergence it reports.
"""
function _validate_reference_chain(entries::Tuple, elements; link=_chain_beam_link(entries))
    events = Tuple{Float64,Float64,Any}[]
    _collect_spec_s!(events, elements, Ref(0.0), Val(_REFERENCE_CHAIN_KINDS))
    # The executing beam is the chain's ENTRY LINK (plan step 8, the owner's answer 9 of 2026-12-08): under
    # `execute!(task, beam)` its current reference is in scope, and every cavity must be of its species and the
    # first declared energy must be its energy (`_chain_beam_link`; under a ReferenceRamp the ramp's run check
    # passes the link itself, after its entrance check: `_check_reference_ramp_run`).
    beam = link
    isempty(events) && return nothing
    (length(events) < 2 && beam.reference === nothing) && return nothing
    compiled = Any[]
    _foreach_unrolled(entry -> _collect_compiled_cavities!(compiled, entry), entries)
    # The compiled walk lists the thin cavities (`_collect_compiled_cavities!`); a PTC cavity's numbers are read
    # from its spec below, so the two walks are matched over the thin events.
    nthin = count(e -> _is_thin_reference_cavity(kind(_event_spec(e[3]))), events)
    length(compiled) == nthin || error(
        "the reference-chain walk found $(nthin) thin cavity spec(s) but the compiled line holds " *
        "$(length(compiled)) cavities; a cavity reached the compiled line without its spec being walked, " *
        "or a container type one walk descends and the other does not. Hand the task specs, or teach " *
        "both walks the container.")
    # Every cavity of either kind declares a reference; in one line they are
    # views of ONE energy profile, so they must compose in s-order: a ring
    # cavity must MATCH the local reference (it does not change it), an
    # accelerating cavity must match and then advance it. This also closes
    # the older quiet hole of two ring cavities declaring different
    # references in one lattice -- the two-E0 mistake Sec. 6a of the theory
    # note exists to make unrepresentable.
    # Seeded with the beam's Lorentz factor, so the first cavity is compared with the beam by the chain's own
    # rule (its tolerance below, the beam's reference a Float64 link); `nothing` without a beam, or under a
    # ReferenceRamp, whose entrance check owns the energy (`_chain_beam_link`).
    running = beam.gamma
    from_beam = running !== nothing
    prev_s = 0.0
    prev_eps = running === nothing ? 0.0 : eps(Float64)
    ithin = 0
    for (i, (s, L, ent)) in enumerate(events)
        spec = _event_spec(ent)
        if _is_thin_reference_cavity(kind(spec))
            op = compiled[(ithin += 1)]
            ckind = op isa ThinAcceleratingCavity ? :accelerating : :ring
            g0 = Float64(op.gamma0)
            op_eps = max(Float64(eps(float(typeof(real(op.gamma0))))), _declared_reference_eps(spec))
            ptc = nothing
        else
            # A PTC finite-length cavity, a ring cavity of the chain (it does not change the reference).
            op = nothing
            ckind = :ring
            g0, op_eps = _ptc_chain_gamma(spec)
            op_eps = max(op_eps, _declared_reference_eps(spec))
            ptc = _ptc_cavity_constructor(kind(spec))
        end
        # The species first: a cavity declaring a particle (a stored `mc2` and `charge`: the voltage route's, or the
        # strength route's beside `gamma0`) declares the beam's, whatever its energy (`_cavity_declared_species`).
        beam.reference === nothing ||
            _check_cavity_species(beam.reference, spec, ckind, s, i, length(events), op_eps, g0;
                                  ramp=get(beam, :ramp, nothing))
        if running !== nothing
            rel = abs(g0 - running) / running
            rel <= 1.0e-10 + 4 * max(op_eps, prev_eps) || throw(ArgumentError(from_beam ?
                _beam_cavity_reference_message(beam.reference, spec, ckind, s, i, length(events), g0;
                                               ramp=get(beam, :ramp, nothing)) :
                _reference_chain_break_message(
                    ckind, s, i, length(events), g0, running, prev_s, _takes_reference_context(spec); ptc=ptc)))
        end
        from_beam = false
        if ckind === :accelerating
            # The exit in Float64 from the compiled entry values, the arithmetic
            # the spec walk applied to the stored ones (the compiled `gamma1`
            # is the same formula in the element's own type).
            _, g1 = _accelerating_exit_pair(Float64(op.strength), Float64(op.phase), Float64(op.beta0), g0)
            running = g1
        else
            running = g0
        end
        prev_s = s
        prev_eps = op_eps
    end
    return nothing
end

"""
    _declared_reference_eps(spec) -> Float64

The rounding unit of the precision a cavity's declared reference was GIVEN in
(plan step 8, fix unit FX-CV, reviewer lead R1-4): the largest `eps` among
the stored reference inputs that are floating-point numbers (`gamma0` on the
strength route, `e0` and `mc2` on the voltage route; the constructors keep
them at the precision they were given in, `_RF_GIVEN_PRECISION_KEYS`,
`_PTC_VOLTAGE_INPUT_KEYS`), `eps(Float64)` for integers, knob expressions
(resolved in Float64) and the physical-input form (the beam's own reference).
The chain's tolerance takes the larger of this and the compiled type's
rounding (the narrower of the precisions the two compared references were
given in: the beam's reference is stored in Float64), so the documented
untyped all-Float32 voltage route ("derives in Float32, compiles in Float64"),
whose gamma0 is a Float32 quotient 1.5e-8 from the beam's, is held at
4 eps(Float32) and not at 4 eps(Float64) (until then it was refused on every
beam, its own Float32 numbers included).
"""
function _declared_reference_eps(spec)
    e = eps(Float64)
    for key in (:gamma0, :e0, :mc2)
        # The strength route's `mc2` (its particle beside gamma0, the owner's answer 11 of 2026-12-08) enters no
        # energy: its precision is the species check's own (`_cavity_declared_species`), never the energy's.
        key === :mc2 && !hasparam(spec, :e0) && continue
        v = getparam(spec, key, nothing)
        v isa AbstractFloat && (e = max(e, Float64(eps(typeof(v)))))
    end
    return e
end

# A PTC finite-length cavity's reference for the chain, in Float64, and its type's rounding: the declared `gamma0`
# (a knob expression resolved without a receipt, as the compile resolves it) or, for the physical-input form, the
# reference in scope it compiled against (`_REFERENCE_CONTEXT`; the compile refused it by name when none was).
function _ptc_chain_gamma(spec)
    T = numeric_type(spec)
    op_eps = T <: AbstractFloat ? Float64(eps(T)) : eps(Float64)
    if _takes_reference_context(spec)
        context = _REFERENCE_CONTEXT[]
        context isa ReferenceParticle || error(
            "the reference-chain walk met a physical-input $(_ptc_cavity_constructor(kind(spec))) with no reference " *
            "in scope; its compile should have refused it by name")
        return Float64(reference_gamma(context)), op_eps
    end
    # the voltage route (plan step 7) declares its energy: gamma0 derived from e0 and mc2 as its compile derives it
    _ptc_voltage_route(spec) && return Float64(_reference_pair_fold(_resolve_knob_param(getparam(spec, :e0)),
                                                                    _resolve_knob_param(getparam(spec, :mc2));
                                                                    source=_ptc_cavity_constructor(kind(spec)))[2]), op_eps
    return Float64(_resolve_knob_param(getparam(spec, :gamma0))), op_eps
end

"""
    _chain_beam_link(entries) -> (; reference, gamma)

The executing beam as the reference chain's ENTRY LINK (plan step 8, the
owner's answer 9 of 2026-12-08: a cavity whose declared reference, species
or energy, differs from the executing beam's is refused by name). Under
`execute!(task, beam)` and a `StrongStrongTask`'s per-beam compile the beam's
current reference is in scope (`_REFERENCE_CONTEXT`); `reference` is it, a
numeric `ReferenceParticle{Float64}`, or `nothing` (a bare representation, a
coordinate-only beam, a compile with no beam: nothing to compare, as the
ramp's entrance check has none there). `gamma` seeds the chain's walk
(`_validate_reference_chain`), so the first declaring cavity is held to the
beam's Lorentz factor by the chain's own rule and tolerance. Under a
`ReferenceRamp` the link is empty (`reference` and `gamma` both `nothing`):
the ramp's run check owns the comparison there and runs after this compile
(`_check_reference_ramp_run`: the beam against the program's record for the
window's first turn, species and energy, every declaring cavity's reference
key against the ramp's knob, the knob against the program, and then this
chain walked again with the beam as its link, `_validate_reference_chain(...;
link)`: every declaring cavity's species and energy against the beam's, at the
window's first turn; fix unit FX-CV, reviewer lead R1-5), so a
beam the program refuses meets the program's message first. The compile caches key a line
holding a reference-declaring cavity on this reference (`_has_reference_cavity`),
so a beam of another reference recompiles and meets the check.
"""
function _chain_beam_link(entries::Tuple)
    context = _REFERENCE_CONTEXT[]
    (context isa ReferenceParticle{Float64} && _reference_ramp_of(entries) === nothing) ||
        return (reference=nothing, gamma=nothing, ramp=nothing)
    return (reference=context, gamma=Float64(reference_gamma(context)), ramp=nothing)
end

# The constructor a reference-declaring kind is built with, read from the registry (`friendly_constructor`), for
# the messages below.
function _cavity_constructor_name(k::Symbol)
    meta = get(ELEMENT_META_BY_KIND, k, nothing)
    ctor = meta === nothing ? nothing : meta.friendly_constructor
    return ctor === nothing ? "ElementSpec{:$(k)}" : string(nameof(ctor))
end

"""
    _cavity_declared_species(spec) -> nothing or (; charge, mc2, eps)

The particle a reference-declaring cavity names: its stored `mc2` and `charge`
(`charge` 1 when absent, the constructors' default; a knob expression resolved
as the compile resolves it), with the rounding of the precision `mc2` was given
in. The voltage route stores them as its physical inputs; the strength route
stores them beside `gamma0` when built with `reference = ReferenceParticle(...)`
(or read back in that stored form, `mc2` and `charge` beside `gamma0`): the owner's answer 11
of 2026-12-08, rounding-triage unit CP; until then a strength-built cavity on
275 GeV protons (gamma0 293.1) was accepted on an electron beam of gamma 293.
`nothing` for a strength route given a bare `gamma0` (it names an energy, not a
particle: held to the beam's Lorentz factor only, the documented gap) and for
the physical-input form (it takes the executing beam's reference).
"""
function _cavity_declared_species(spec)
    (_takes_reference_context(spec) || !hasparam(spec, :mc2)) && return nothing
    mc2 = _resolve_knob_param(getparam(spec, :mc2))
    charge = _resolve_knob_param(getparam(spec, :charge, 1))
    m_eps = mc2 isa AbstractFloat ? Float64(eps(typeof(mc2))) : eps(Float64)
    return (charge=Float64(charge), mc2=Float64(mc2), eps=m_eps)
end

# The species half of the beam link: the declared charge exactly, the declared rest energy within the chain's
# relative tolerance (1e-10 plus four units of roundoff of the less precise of the cavity's type and the precision
# `mc2` was given in; a different species differs by orders of magnitude, a rounded one by roundoff).
# `g0` is the cavity's declared (entry) Lorentz factor as the chain read it, in Float64: the strength route's remedy
# energy (the voltage route's is its stored e0 over mc2, as before the strength route stored a particle).
function _check_cavity_species(ref::ReferenceParticle, spec, ckind::Symbol, s, i, n, op_eps, g0; ramp=nothing)
    declared = _cavity_declared_species(spec)
    declared === nothing && return nothing
    (declared.charge == Float64(ref.charge) &&
     abs(declared.mc2 - ref.mc2) <= (1.0e-10 + 4 * max(op_eps, declared.eps)) * ref.mc2) && return nothing
    ctor = _cavity_constructor_name(kind(spec))
    voltage_route = hasparam(spec, :e0)
    remedies = ramp === nothing ?
        "Build the cavity on the beam's reference, $(ctor)(...; " *
        (voltage_route ? _cavity_voltage_text(spec) : _cavity_strength_text(spec)) * ", reference = " *
        "beam.reference), or " * _physical_input_text(spec) * ", or track a beam on the cavity's reference, " *
        "$(_cavity_reference_text(declared.charge, declared.mc2,
                                   voltage_route ? Float64(_resolve_knob_param(getparam(spec, :e0))) / declared.mc2 : g0))." :
        _ramp_cavity_remedy(spec, ctor)
    throw(ArgumentError(
        "cavity reference chain broken: the $(ckind) cavity at s = $(s) m (cavity $(i) of $(n), $(ctor)) declares " *
        "the particle charge " *
        "$(declared.charge), mc2 = $(declared.mc2) eV (" *
        (voltage_route ? "its voltage route's reference" : "the particle its strength route's gamma0 = $(g0) names") *
        "), but the executing beam's " *
        "current reference is $(_ramp_describe(ref)): a cavity's declared reference must be the beam it tracks " *
        (voltage_route ? "(its strength charge V / (beta0 e0) and its reference pair are that particle's). " :
         "(its dimensionless strength is normalised to that particle's reference). ") * remedies))
end

# The beam link's energy refusal: the first declaring cavity's gamma0 against the executing beam's, both
# references named, and the remedies that pass the same check ON THE ROUTE THAT PRINTS THEM (plan step 8, fix unit
# FX-CV2, reviewer lead R1b-1: under a ReferenceRamp the off-ramp remedies -- a plain reference, a plain gamma0, a
# beam rebuilt on the cavity's energy -- are refused by the ramp's own checks, so the ramp's remedy is printed, the
# one its other refusals print). Every remedy printed is built as written and run in the suite.
function _beam_cavity_reference_message(ref::ReferenceParticle, spec, ckind::Symbol, s, i, n, g0; ramp=nothing)
    ctor = _cavity_constructor_name(kind(spec))
    declared = _cavity_declared_species(spec)
    particle = declared === nothing ? "" : " (charge $(declared.charge), mc2 = $(declared.mc2) eV, so E0 = " *
                                           "$(g0 * declared.mc2) eV)"
    gbeam = Float64(reference_gamma(ref))
    remedies = if ramp !== nothing
        _ramp_cavity_remedy(spec, ctor)
    else
        species = declared === nothing ? (charge=Float64(ref.charge), mc2=Float64(ref.mc2)) : declared
        "Build the cavity on the beam's reference, $(ctor)(...; reference = beam.reference) (beside its " *
        (hasparam(spec, :e0) ? "voltage" : "strength; or gamma0 = $(gbeam) beside its strength") * "), or " *
        _physical_input_text(spec) * ", or build the beam on the cavity's reference, " *
        "$(_cavity_reference_text(species.charge, species.mc2, g0))."
    end
    return "cavity reference chain broken at its entry, the executing beam: the $(ckind) cavity at s = $(s) m " *
           "(cavity $(i) of $(n), $(ctor)) declares gamma0 = $(g0)$(particle), " *
           "but the executing beam's current reference is $(_ramp_describe(ref)), gamma0 = $(gbeam): a cavity's " *
           "declared reference must be the beam it tracks (its strength is normalised to that reference and its " *
           "wave number k = 2 pi frequency / (beta0 c) reads beta0 from it), and the first cavity of a line " *
           "declares the beam's entry reference. " * remedies
end

# The strength keyword(s) of a reference-declaring kind, as a remedy spells them (`strength`, or the PTC crab's
# `strengthX`/`strengthY`): the strength route's remedy, the cavity rebuilt on the beam's reference.
_cavity_strength_text(spec) = join(("$(k) = <strength>" for k in (kind(spec) in _PTC_REFERENCE_KINDS ?
                                                                 _ptc_strength_keys(kind(spec)) : (:strength,))), ", ")

# The voltage keyword(s) of a reference-declaring kind, as a remedy spells them (`voltage`, or the PTC crab's
# `voltageX`/`voltageY`).
_cavity_voltage_text(spec) = join(("$(v) = <volts>" for v in (kind(spec) in _PTC_REFERENCE_KINDS ?
                                                                _ptc_voltage_keys(kind(spec)) : (:voltage,))), ", ")

# The physical-input form as a remedy names it, per kind: a thin cavity's is its voltage alone; a PTC cavity's is
# either route with no reference input (no gamma0, e0, mc2, charge or reference), the reference in scope read at compile.
_physical_input_text(spec) = kind(spec) in _PTC_REFERENCE_KINDS ?
    "give it no reference input, neither gamma0 nor e0, mc2, charge or reference (the physical-input form, beside " *
    "its strength or its voltage, which takes the executing beam's reference at compile)" :
    "give it its voltage alone, $(_cavity_constructor_name(kind(spec)))(...; voltage = <volts>) (the physical-input " *
    "form, which takes the executing beam's reference at compile)"

# A reference written out so it can be pasted: the explicit ReferenceParticle form at a Lorentz factor.
_cavity_reference_text(charge, mc2, gamma0) =
    "ReferenceParticle(; charge = $(repr(Float64(charge))), mc2 = $(repr(Float64(mc2))), gamma0 = $(repr(Float64(gamma0))))"

# The ramp's remedy, the wording of `_check_reference_ramp_run`'s own refusals: the voltage route on the ramp's
# reference, whose energy input reads the ramp's knob (the only spelling the ramp accepts that also follows it).
_ramp_cavity_remedy(spec, ctor) =
    "Beside a ReferenceRamp, build it on the ramp's reference with its voltage, $(ctor)(...; " *
    "$(_cavity_voltage_text(spec)), reference = ref), ref the ReferenceRamp's reference, so its strength and " *
    "reference pair follow the knob."

# The chain validator's refusal: the declared pair against the local
# reference, and the remedy for the spelling that declared it -- a literal,
# knob-built or strength-built cavity renormalizes to the local reference; a
# PHYSICAL-INPUT cavity (`voltage` alone) declared nothing, its pair is the
# reference in scope it compiled against, and the ordered walk
# (`_bind_accelerating_chain`) re-prepares it downstream of an accelerating
# cavity, so the message says which form it met (review lead R6-4). A PTC
# finite-length cavity (`ptc`, its constructor's name; plan step 6) is named
# with the spelling that declares the local reference.
function _reference_chain_break_message(ckind::Symbol, s, i, n, g0, running, prev_s, physical_input::Bool;
                                        ptc::Union{Nothing,String}=nothing)
    head = "cavity reference chain broken at the $(ckind) cavity at s = $(s) (cavity $(i) of $(n)" *
           (ptc === nothing ? "" : ", a $(ptc)") * "): it " *
           "declares gamma0 = $(g0), but the chain's local reference there is gamma = $(running) (set at " *
           "s = $(prev_s)). "
    ptc === nothing || return head *
        (physical_input ? "It is the physical-input form (no `gamma0` and no `reference`): the gamma0 it declares " *
                          "is the reference in scope it compiled against (the executing beam's). " : "") *
        "Give it the local reference: $(ptc)(...; gamma0 = $(running)), or $(ptc)(...; reference = " *
        "ReferenceParticle(; charge, mc2, E0 = gamma * mc2)); elements carry ratios, and the line only checks " *
        "that the declared ratios compose."
    physical_input && return head *
        "This cavity is the physical-input form (`voltage` alone): the pair it declares is the reference in " *
        "scope it compiled against (the executing beam's entry reference, or compile_runtime's `reference`), " *
        "not the chain's local reference, and the ordered walk that re-prepares a physical-input cavity " *
        "downstream of an accelerating cavity did not reach it. Compile the line through a task, or give the " *
        "cavity the local reference, reference = ReferenceParticle(; charge, mc2, E0 = gamma * mc2)."
    return head * "Renormalize the cavity to the local reference; elements carry ratios, and the line only " *
                  "checks that the declared ratios compose."
end

# The compiled cavities of a bound line in op order, through the frame
# wrappers, the kept-whole sub-line and the turn-modulation wrapper (its
# NOMINAL element, the compiled declaration): the reference chain's second
# walk. Entries other than physics entries hold no cavity.
_collect_compiled_cavities!(out, entry::PhysicsEntry) = _collect_compiled_cavities!(out, entry.element)
_collect_compiled_cavities!(out, entry) = out
_collect_compiled_cavities!(out, op::Union{ThinRFCavity,ThinAcceleratingCavity}) = (push!(out, op); out)
_collect_compiled_cavities!(out, op::TurnModulated) = _collect_compiled_cavities!(out, op.base)
_collect_compiled_cavities!(out, op::MisalignedElement) = _collect_compiled_cavities!(out, op.inner)
_collect_compiled_cavities!(out, op::RefTilted) = _collect_compiled_cavities!(out, op.inner)
_collect_compiled_cavities!(out, op::CompositeLine) =
    (_foreach_unrolled(o -> _collect_compiled_cavities!(out, o), op.ops); out)

"""
A closed ring cannot contain an accelerating cavity: re-traversing one
re-applies a reference-energy step whose exit reference the lattice's
declarations do not carry, so the second pass is tracked against a wrong
reference with no error anywhere downstream. Refused loudly at `execute!`
whenever more than a single first pass is requested; multipass recirculation
is the knob-per-pass unrolling of the design note, not repetition.
"""
function _has_accelerating_cavity(elements)
    acc = Tuple{Float64,Float64,Any}[]
    _collect_spec_s!(acc, elements, Ref(0.0), Val(:thin_accelerating_cavity))
    return !isempty(acc)
end

function _runtime_line_entries(elements)
    out = Any[]
    hook_counter = Ref(0)
    _append_runtime_line!(out, elements, hook_counter)
    return Tuple(out)
end

function _append_runtime_line!(out, elements::Tuple, hook_counter)
    for element in elements
        _append_runtime_line!(out, element, hook_counter)
    end
    return out
end

function _append_runtime_line!(out, element::AbstractVector, hook_counter)
    for item in element
        _append_runtime_line!(out, item, hook_counter)
    end
    return out
end

function _append_runtime_line!(out, entry::LineEntry, hook_counter)
    spec = getfield(entry, :spec)
    # An in-line observer placed in a line is still an in-line observer; only a
    # physical element goes through the placement's parameter merge.
    spec isa AbstractElementSpec ||
        return _append_runtime_line!(out, spec, hook_counter)
    # A placement whose spec is a line (an own-state sub-line its parent kept
    # whole) compiles to one `CompositeLine`: a hook inside it is refused by
    # name, not by `compile_runtime`'s missing method (F-81).
    spec isa ElementSpec{:line} && _refuse_hooks_in_whole_line(spec)
    push!(out, PhysicsEntry(compile_runtime(entry)))
    return out
end

function _append_runtime_line!(out, element, hook_counter)
    # A collision marker in a single-beam line is inert (R2, 2026-11-26): it
    # appends nothing. Before this arm it fell through to
    # `_runtime_or_existing(element) = element` as a physics entry and the
    # first turn called it as a map (`MethodError: ... not callable`).
    _inert_in_single_beam(element) && return out
    line_entry = _line_entry_or_nothing(element, hook_counter)
    if line_entry !== nothing
        push!(out, line_entry)
        return out
    end
    # A line spec reaching this walk whole -- an own-state line placed bare,
    # any line nested in a tuple or a vector -- compiles to one `CompositeLine`
    # (`compile_runtime(::ElementSpec{:line})`); a hook inside it is refused
    # by name first (F-81).
    element isa ElementSpec{:line} && _refuse_hooks_in_whole_line(element)
    runtime = _runtime_or_existing(element)
    if runtime isa Tuple
        _append_runtime_line!(out, runtime, hook_counter)
    else
        push!(out, PhysicsEntry(runtime))
    end
    return out
end

_line_entry_or_nothing(element, hook_counter) = nothing
_line_entry_active(entry, ctx) = false
_line_entry_requires_diagnostics(entry) = false

"""
    _physics_line(entries::Tuple) -> Tuple

The compiled physics elements of a runtime entries tuple, in line order, the
hook entries dropped. Generated from the entries' TYPE with literal indices
(`PhysicsEntry` against the hook entry types is a type-level test), because
the generator form `Tuple(e.element for e in entries if e isa PhysicsEntry)`
boxed the whole heterogeneous isbits tuple per element -- 206 kB per call on
a 40-element line of eight types -- and `execute!` takes this line on every
call (2026-10-16 neighbour audit, U9-4; `_foreach_unrolled` in
src/elements/turn_modulated.jl is the same unroll for the walks that return
nothing).
"""
@generated function _physics_line(entries::Tuple)
    picks = [:(entries[$i].element) for (i, E) in enumerate(entries.parameters) if E <: PhysicsEntry]
    return :(($(picks...),))
end

_has_line_hooks(entries::Tuple) = any(entry -> entry isa Union{LineObserverEntry,LineActionEntry}, entries)

# The segments hold their element tuple in a `Ref` because the per-turn update
# is PURE (`update_line`, docs/design/turn_modulation.md section 4.4): the turn
# loop reads the tuple out, rebuilds it and stores the rebuilt tuple back,
# which is what carries a stateful rule's successor from turn to turn. A plan
# built later under another plan key starts from the COMPILED (nominal)
# elements in `runtime_entries_cache`, not from a sibling plan's stored tuple:
# exact for stateless rules (the shipped `WhiteNoise` and `TurnTable` are
# functions of the absolute turn alone), and the reason a stateful rule would
# have to keep its state in the element rather than in the tuple.
struct FusedSegment{Elems}
    elements::Base.RefValue{Elems}
end
FusedSegment(elems::Tuple) = FusedSegment{typeof(elems)}(Ref(elems))

struct IsolatedSegment{Elem}
    element::Base.RefValue{Elem}
end
IsolatedSegment(elem) = IsolatedSegment{typeof(elem)}(Ref(elem))

"""
A fused segment that ALSO folds luminosity, emitted instead of `FusedSegment`
when `luminosity_tracking = :fused` and the segment carries luminosity-producing
elements. `beams` names those elements in line order, so each gets its own
`last_luminosity` from its own accumulator and the artifact's per-element
channels keep their attribution. `elements` is a `Ref` for the same reason as
`FusedSegment`'s; `beams` is captured at plan build, which is exact while no
strong beam is turn-modulated (none declares a rule today).
"""
struct LuminousFusedSegment{Elems,Beams}
    elements::Base.RefValue{Elems}
    beams::Beams
end
LuminousFusedSegment(elems::Tuple, beams) =
    LuminousFusedSegment{typeof(elems),typeof(beams)}(Ref(elems), beams)

struct ObserverSegment{O}
    observer::O
end

struct ActionSegment{A}
    action::A
end

# The in-line hook entries of a compiled line, in line order, resolved ONCE
# per execute! (weak-strong) or per block compilation (strong-strong), and
# unrolled (`_foreach_unrolled`): `for entry in entries` over an isbits tuple
# of mixed element types re-boxes the WHOLE tuple at every iteration, a cost
# quadratic in the line length that every task leaving the fast loop paid once
# per turn until the 2026-10-16 neighbour audit (lead U1-3, localised by U9:
# ~200 kB/turn on 40 elements of 8 types, ~490 kB/turn on the two
# strong-strong lines of the same shape) and this walk still paid once per
# call (190 kB, U9-4) until the same audit's fix group F.
function _line_hook_entries(entries::Tuple)
    hooks = Any[]
    _foreach_unrolled(entries) do entry
        entry isa Union{LineObserverEntry,LineActionEntry} && push!(hooks, entry)
        nothing
    end
    return hooks
end

# Per turn: only the hooks are consulted, so a hook-less line never touches
# its entries tuple. The Tuple method is the one-shot form for callers that
# hold no hoisted hook vector (tests; never a turn loop).
function _active_plan_key(hooks::Vector{Any}, ctx, task_diagnostics::Bool,
                          luminosity_tracking::Symbol=:isolated)
    isempty(hooks) && return ((), task_diagnostics, luminosity_tracking)
    active_hooks = Int[]
    for entry in hooks
        _line_entry_active(entry, ctx) && push!(active_hooks, entry.hook_index)
    end
    return (Tuple(active_hooks), task_diagnostics, luminosity_tracking)
end
_active_plan_key(entries::Tuple, ctx, task_diagnostics::Bool,
                 luminosity_tracking::Symbol=:isolated) =
    _active_plan_key(_line_hook_entries(entries), ctx, task_diagnostics, luminosity_tracking)

# ---------------------------------------------------------------------------
# The explicit CUDA cuts of a TrackingTask (docs/design/gpu_line_segments.md, D5 to D7): `SegmentCuts` and
# `SubLines` are resolved once per `execute!` against the task's placements into start positions on its
# compiled physics line, refused by name when they cannot be honoured, and applied by the plan builder.
# ---------------------------------------------------------------------------

const _NO_TASK_SEGMENT_CUTS = (cuts=(), paths=(), fallback=(), rule=:auto)

"""
    _physics_placements(elements) -> Vector{Any}

The placement (`LineEntry`) behind each operation of a task's compiled physics
line, in line order, `nothing` for an operation that has none (a spec or a
runtime op given in a tuple): the walk `_append_runtime_line!` takes, without
compiling. The caller checks the count against the compiled line's, so a walk
that drifted from the compile's is refused by name, never trusted.
"""
function _physics_placements(elements)
    out = Any[]
    _physics_placements!(out, elements)
    return out
end
_physics_placements!(out, xs::Union{Tuple,AbstractVector}) = (foreach(x -> _physics_placements!(out, x), xs); out)
function _physics_placements!(out, entry::LineEntry)
    spec = getfield(entry, :spec)
    spec isa AbstractElementSpec || return _physics_placements!(out, spec)
    push!(out, entry)
    return out
end
function _physics_placements!(out, element)
    _inert_in_single_beam(element) && return out
    _line_entry_or_nothing(element, Ref(0)) === nothing || return out
    if element isa AbstractElementSpec
        push!(out, nothing)
    else
        runtime = _runtime_or_existing(element)
        runtime isa Tuple ? _physics_placements!(out, runtime) : push!(out, nothing)
    end
    return out
end

_placement_label(placements, ops, i) = placements[i] === nothing ?
    "operation $(i) ($(nameof(typeof(ops[i]))))" : "operation $(i), $(entry_path(placements[i]))"
# The label of the operation `offset + k` (a planner names the k-th member of a run starting after `offset`).
struct _PlacementLabeler{P,O}
    placements::P
    ops::O
    offset::Int
end
(l::_PlacementLabeler)(k) = _placement_label(l.placements, l.ops, l.offset + k)

Base.@nospecializeinfer function _resolve_task_segment_cuts(task, policy, @nospecialize(runtime_elems), rep)
    elems = runtime_elems isa Base.RefValue ? runtime_elems[] : runtime_elems
    ops = elems isa Tuple ? elems : (elems,)
    n = length(ops)
    placements = _physics_placements(task.elements)
    length(placements) == n || error(
        "internal: the task's placement walk found $(length(placements)) operations where the compiled line " *
        "has $(n) (`_physics_placements` against `_append_runtime_line!`)")
    seg = policy.segments
    # A line compiled to ONE operation (a kept-whole line given whole: reviewer R3's lead R3-14) has nothing
    # to cut, whatever the form; said so by name rather than by an empty range or "no placement paths".
    n == 1 && throw(ArgumentError(
        "`$(seg)`: the task's compiled line is one operation" * _single_operation_name(task.elements, placements) *
        " (a line kept whole, e.g. by its misalignment, is tracked as one operation in its own frame), so there " *
        "is nothing to cut: use `segments = :auto`"))
    sizes, aligns = _cuda_op_layout(ops)
    room = _cuda_segment_budget(policy, rep, TrackingContext())
    label = _PlacementLabeler(placements, ops, 0)
    starts, fallback = seg isa SegmentCuts ?
        (_resolve_segment_cuts(seg, placements, ops, sizes, aligns, room), String[]) :
        _resolve_sub_lines(seg, placements, ops, sizes, aligns, room)
    paths = Tuple(label(i) for i in vcat(1, starts))
    return (cuts=Tuple(starts), paths=paths, fallback=Tuple(fallback), rule=seg)
end

# The name of a task's single operation for the refusal above: its placement path, else the line it
# was given as.
function _single_operation_name(elements, placements)
    p = placements[1]
    p === nothing || return ", `$(entry_path(p))`"
    only_elem = length(elements) == 1 ? first(elements) : nothing
    only_elem isa ElementSpec{:line} && return ", the line `$(line_name(only_elem))`"
    return ""
end

# A remedy a refusal prints is first resolved through the same rule and printed only if accepted;
# otherwise the refusal offers `segments = :auto` (reviewer R3's lead R3-6: D6's "checked before it is
# printed"). `cuts` are the remedy's cuts, as `SegmentCuts` takes them.
function _segment_cuts_remedy(cuts::AbstractVector, placements, ops, sizes, aligns, room)
    isempty(cuts) && return "`segments = :auto`"
    remedy = try
        SegmentCuts(Tuple(cuts))
    catch err
        err isa ArgumentError || rethrow()
        return "`segments = :auto`"
    end
    accepted = try
        _resolve_segment_cuts(remedy, placements, ops, sizes, aligns, room; remedy_check=true)
        true
    catch err
        err isa ArgumentError || rethrow()
        false
    end
    return accepted ? "`$(remedy)`" : "`segments = :auto`"
end

function _resolve_segment_cuts(seg::SegmentCuts, placements, ops, sizes, aligns, room; remedy_check::Bool=false)
    n = length(ops)
    positions = Int[]
    for c in seg.cuts
        if c isa Int
            2 <= c <= n || _refuse_cut(remedy_check, () ->
                "`SegmentCuts($(c))`: the task's compiled line has $(n) operations; a cut is the position of " *
                "the operation that starts a segment, from 2 to $(n)")
            push!(positions, c)
            continue
        end
        sel = _parse_selector(c)
        matched = Bool[p !== nothing && _entry_matches(p, sel) for p in placements]
        runs = Int[i for i in 2:n if matched[i] && !matched[i - 1]]
        others = Any[x for x in seg.cuts if x !== c]
        # A selector reaching a member of a kept-whole line is refused whatever else it matches (D2; reviewer
        # R3's lead R3-2: one that also matched loose placements cut those and skipped the members silently).
        inside = _selector_inside_kept_whole(sel, placements)
        inside === nothing || _refuse_cut(remedy_check, () ->
            "`SegmentCuts($(repr(c)))`: the selector reaches a member of the kept-whole line `$(inside)`, ONE " *
            "operation (a line with state of its own, e.g. a misaligned assembly, tracked inside its frame), " *
            "which no cut can enter" * (isempty(runs) ? "" : " (it also matches operation(s) $(join(runs, ", ")) " *
            "outside it)") * ": cut before the kept-whole line, " *
            _segment_cuts_remedy(vcat(others, runs, Any[inside]), placements, ops, sizes, aligns, room))
        any(matched) || _refuse_cut(remedy_check, () ->
            "`SegmentCuts($(repr(c)))` matches no placement of the task's line: `line_tree(line)` prints " *
            "its placement paths (a selector names a path such as \"RING/CELL[5]\" or \"RING//QF\")")
        # A selector whose every match starts the line cuts nothing, as `SegmentCuts(1)` is refused (reviewer
        # R3's lead R3-1: it resolved to no cut, silently); the remedy cuts after its first run.
        if isempty(runs)
            after = findfirst(!, matched)
            _refuse_cut(remedy_check, () ->
                "`SegmentCuts($(repr(c)))`: its only match starts the line ($(_placement_label(placements, ops, 1))), " *
                "and a cut before operation 1 cuts nothing (as `SegmentCuts(1)` does): cut after it, " *
                _segment_cuts_remedy(after === nothing ? others : vcat(others, Any[after]),
                                     placements, ops, sizes, aligns, room))
        end
        append!(positions, runs)
    end
    allunique(positions) || _refuse_cut(remedy_check, () ->
        "`$(seg)` reaches position $(first(p for p in positions if count(==(p), positions) > 1)) twice " *
        "(two spellings of one cut); give each cut once")
    sort!(positions)
    # Every piece over the budget, not only the first (reviewer R3's lead R3-6): the remedy is the union of
    # each piece's greedy cuts, checked before it is printed.
    bounds = vcat(1, positions, n + 1)
    over = Tuple{Int,Int,Int}[]
    extra = Int[]
    for j in 1:(length(bounds) - 1)
        a, b = bounds[j], bounds[j + 1] - 1
        bytes = _segment_layout_bytes(sizes, aligns, a, b)
        bytes <= room.budget && continue
        push!(over, (a, b, bytes))
        append!(extra, _greedy_segment_starts(sizes[a:b], aligns[a:b], room.budget, typemax(Int);
                                              what=_PlacementLabeler(placements, ops, a - 1))[2:end] .+ (a - 1))
    end
    isempty(over) && return positions
    a1, b1, bytes1 = first(over)
    _refuse_cut(remedy_check, () ->
        "`$(seg)`: $(length(over)) segment(s) do not fit; the first, from $(_placement_label(placements, ops, a1)) " *
        "to $(_placement_label(placements, ops, b1)), needs $(bytes1) B of kernel arguments, over the " *
        "$(room.budget) B a fused CUDA segment may hold ($(room.limit) B, the device's limit, less " *
        "$(room.fixed) B for the beam, the turn count and the context): add the cut(s) $(join(extra, ", ")), " *
        _segment_cuts_remedy(sort!(vcat(positions, extra)), placements, ops, sizes, aligns, room) *
        ", or use `segments = :auto`")
end

# A refusal of the cut resolution; while a remedy is being checked (`_segment_cuts_remedy`), a refusal needs
# no text of its own.
_refuse_cut(remedy_check::Bool, message) = throw(ArgumentError(remedy_check ? "remedy refused" : message()))

# The kept-whole line (a placement whose spec is a line: ONE compiled operation) whose members a selector
# reaches without naming the line itself, or `nothing`. A selector matches by path prefix, so one naming the
# kept-whole line (or a line above it) also reaches its members; that is a cut before the line, not inside it.
function _selector_inside_kept_whole(sel, placements)
    for p in placements
        p === nothing && continue
        spec = getfield(p, :spec)
        spec isa ElementSpec{:line} || continue
        _entry_matches(p, sel) && continue
        for m in line_entries(spec)
            _path_matches(sel.segments, _join_placement_path(getfield(p, :path), getfield(m, :path))) &&
                return entry_path(p)
        end
    end
    return nothing
end

# The runs of operations of `range` sharing their path's first `level + 1` segments (one sub-line
# occurrence at depth `level`), an operation placed shallower in a run of its own kind (`:loose`). A
# kept-whole line (`kept[i]`: its placement's spec is a line, compiled to ONE operation) is the sub-line
# its own path names (reviewer R3's lead R3-4: as a leaf, two adjacent girders merged into one group).
function _sub_line_groups(paths, range, level::Int, kept=nothing)
    groups = UnitRange{Int}[]
    key_of(i) = _sub_line_key(paths[i], level, kept !== nothing && kept[i])
    start = first(range)
    for i in (first(range) + 1):last(range)
        key_of(i) == key_of(i - 1) || (push!(groups, start:(i - 1)); start = i)
    end
    push!(groups, start:last(range))
    return groups
end

# A run that does not fit: its own sub-lines one level deeper, recursively, then its leaves by size.
_sub_line_key(p, level, kept::Bool) =
    p === nothing ? :loose : length(p) >= level + (kept ? 1 : 2) ? p[1:(level + 1)] : :loose

function _place_sub_line!(starts, r, level, paths, placements, ops, sizes, aligns, budget, kept=nothing)
    if _segment_layout_bytes(sizes, aligns, first(r), last(r)) <= budget
        push!(starts, first(r))
        return starts
    end
    inner = _sub_line_groups(paths, r, level + 1, kept)
    if length(inner) > 1
        for g in inner
            _place_sub_line!(starts, g, level + 1, paths, placements, ops, sizes, aligns, budget, kept)
        end
    else
        append!(starts, _greedy_segment_starts(sizes[r], aligns[r], budget, typemax(Int);
            what=_PlacementLabeler(placements, ops, first(r) - 1)) .+ (first(r) - 1))
    end
    return starts
end

function _resolve_sub_lines(seg::SubLines, placements, ops, sizes, aligns, room)
    n = length(ops)
    paths = Any[p === nothing ? nothing : getfield(p, :path) for p in placements]
    kept = Bool[p !== nothing && getfield(p, :spec) isa ElementSpec{:line} for p in placements]
    deepest = maximum((paths[i] === nothing ? 0 : length(paths[i]) - (kept[i] ? 1 : 2) for i in eachindex(paths));
                      init=0)
    first_path = findfirst(!isnothing, paths)
    line = first_path === nothing ? nothing : paths[first_path][1][1]
    deepest == 0 && throw(ArgumentError(
        "`$(seg)`: the task's line " * (line === nothing ? "(a tuple of elements, no placement paths)" : "`$(line)`") *
        " has no sub-line at any level: use `segments = :auto` or `MaxSegment(...)`"))
    seg.level <= deepest || throw(ArgumentError(
        "`$(seg)`: the line `$(line)` has no sub-line at level $(seg.level) (its deepest is $(deepest)): " *
        "`SubLines(level = $(deepest))`, or `segments = :auto`"))
    fits(r) = _segment_layout_bytes(sizes, aligns, first(r), last(r)) <= room.budget
    starts = Int[]
    fallback = String[]
    groups = _sub_line_groups(paths, 1:n, seg.level, kept)
    for chunk in Iterators.partition(groups, seg.per_segment)
        r = first(first(chunk)):last(last(chunk))
        if fits(r)
            push!(starts, first(r))
            continue
        end
        # a chunk of several sub-lines that does not fit is cut back to single sub-lines, recorded and warned
        # like any other fallback (the owner's "one warning naming it and the cuts in the receipt"; reviewer
        # R3's lead R3-3: it was silent)
        length(chunk) > 1 && push!(fallback, "the $(length(chunk)) sub-lines from " *
            _placement_label(placements, ops, first(r)) * " to " * _placement_label(placements, ops, last(r)) *
            " (`per_segment = $(seg.per_segment)`), cut back to single sub-lines")
        for g in chunk
            fits(g) && (push!(starts, first(g)); continue)
            push!(fallback, _placement_label(placements, ops, first(g)) * " to " * _placement_label(placements, ops, last(g)) *
                            ", cut at deeper sub-lines or by size")
            _place_sub_line!(starts, g, seg.level, paths, placements, ops, sizes, aligns, room.budget, kept)
        end
    end
    isempty(fallback) || @warn("`$(seg)`: $(length(fallback)) piece(s) did not fit the device's kernel-parameter " *
        "limit ($(room.budget) B for the line's elements) as requested; the first: $(first(fallback)). Every cut is " *
        "in the `:tracking_turn_timing` receipt (`segment_cuts`, `segment_fallback`)")
    sort!(unique!(starts))
    return filter(!=(1), starts), fallback
end

# The plan of a TrackingTask's turn: its key (the hooks active at `ctx`, the diagnostics, the luminosity
# route), the cached plan or a new one built and, on CUDA, pre-flighted before it is cached (reviewer R3's lead
# R3-13) -- the one lookup the turn loop calls, before the turn's task-level actions (R3b-2) and after them.
# `get`/`setindex!` rather than `get!(cache, key) do`: the do-block closure captures the isbits entries tuple BY
# VALUE, a copy of the whole line every turn (U1-3).
function _tracking_turn_plan!(task, live_entries, live_hooks, ctx, artifact_diagnostics, reset_state, tune_state,
                              segment_cuts, rep, policy)
    task_diagnostics = requires_elementwise_tracking(task.observers, ctx) || artifact_diagnostics
    plan_key = _active_plan_key(live_hooks, ctx, task_diagnostics, task.luminosity_tracking)
    plan = get(task.plan_cache, plan_key, nothing)
    if plan === nothing
        plan = _build_tracking_plan(live_entries, plan_key, reset_state, tune_state; cuts=segment_cuts)
        # every kernel of the new plan checked before the turn's first segment runs: a refusal leaves the beam
        # as the turn found it
        _cuda_preflight_plan!(plan, rep, policy, ctx)
        task.plan_cache[plan_key] = plan
    end
    return plan
end

# The pre-flight of a turn plan on CUDA (reviewer R3's lead R3-13, "validate before you mutate"): each fused
# segment's kernels (`_cuda_preflight!`: every piece of a cut, every lifted strong beam) and each isolated
# element's, checked against the policy's thread count once, when the plan is built, before any segment of the
# turn runs; the hooks, resets and tune bindings launch no policy-sized kernel. Inert on the host.
_cuda_preflight_plan!(plan, rep, policy, ctx) = nothing
function _cuda_preflight_plan!(plan::Tuple, rep, policy::ResolvedCUDAExecutionPolicy, ctx)
    for segment in plan    # once per plan build, not per turn
        _cuda_preflight_segment!(segment, rep, policy, ctx)
    end
    return nothing
end
_cuda_preflight_segment!(segment, rep, policy, ctx) = nothing
_cuda_preflight_segment!(segment::FusedSegment, rep, policy, ctx) = _cuda_preflight!(rep, segment.elements[], 1, policy, ctx)
_cuda_preflight_segment!(segment::IsolatedSegment, rep, policy, ctx) = _cuda_preflight_isolated!(rep, segment.element[], policy)

function _build_tracking_plan(entries::Tuple, plan_key, reset_state=nothing, tune_state=nothing;
                              cuts::Tuple=())
    active_hooks, task_diagnostics, luminosity_tracking = plan_key
    active_set = Set(active_hooks)
    segments = Any[]
    fused = Any[]
    tracked = Any[]
    pending_line_diagnostics = Ref(_count_active_line_diagnostics(entries, active_set))
    _append_tracking_segments!(segments, fused, tracked, entries, active_set,
                               task_diagnostics, pending_line_diagnostics,
                               luminosity_tracking, reset_state, tune_state, cuts)
    _flush_fused_segment!(segments, fused, task_diagnostics, luminosity_tracking)
    return Tuple(segments)
end

function _count_active_line_diagnostics(entries::Tuple, active_hooks::Set)
    count = 0
    for entry in entries
        if entry isa LineObserverEntry &&
           entry.hook_index in active_hooks &&
           _line_entry_requires_diagnostics(entry)
            count += 1
        end
    end
    return count
end

function _append_tracking_segments!(segments, fused, tracked, entries::Tuple,
                                    active_hooks::Set, task_diagnostics::Bool,
                                    pending_line_diagnostics::Base.RefValue,
                                    luminosity_tracking::Symbol=:isolated,
                                    reset_state=nothing, tune_state=nothing, cuts::Tuple=())
    physics_index = 0
    for (entry_index, entry) in enumerate(entries)
        if entry isa PhysicsEntry
            elem = entry.element
            physics_index += 1
            # A task's explicit CUDA cut (`SegmentCuts`, `SubLines`; docs/design/gpu_line_segments.md, D5):
            # the operation at a cut position starts a new fused segment, as one after an in-line hook does.
            physics_index in cuts && _flush_fused_segment!(segments, fused, task_diagnostics, luminosity_tracking)
            push!(tracked, elem)
            if elem isa PhaseSpaceReset
                reset_state === nothing && throw(ArgumentError(
                    "PhaseSpaceReset requires the capture state of a TrackingTask"))
                _flush_fused_segment!(segments, fused, task_diagnostics, luminosity_tracking)
                push!(segments, PhaseSpaceResetSegment(reset_state))
                continue
            end
            if elem isa ParticleLinear6D
                tune_state === nothing && throw(ArgumentError(
                    "ParticleLinear6D requires the binding state of a TrackingTask"))
                _flush_fused_segment!(segments, fused, task_diagnostics, luminosity_tracking)
                push!(segments, ParticleTuneSegment(tune_state.bindings[entry_index]))
                continue
            end
            diagnostics_required = task_diagnostics || pending_line_diagnostics[] > 0
            # `luminosity_tracking === :isolated` is the ONLY new conjunct.
            # `requires_isolated_tracking` stays an element-level fact; the
            # option is a task-level veto over it, not a replacement.
            if diagnostics_required && luminosity_tracking === :isolated &&
               requires_isolated_tracking(elem)
                _flush_fused_segment!(segments, fused, task_diagnostics, luminosity_tracking)
                push!(segments, IsolatedSegment(elem))
            else
                push!(fused, elem)
            end
        elseif entry isa LineObserverEntry
            entry.hook_index in active_hooks || continue
            _flush_fused_segment!(segments, fused, task_diagnostics, luminosity_tracking)
            prepare_observer!(entry.observer.observer, Tuple(tracked))
            push!(segments, ObserverSegment(entry.observer))
            if _line_entry_requires_diagnostics(entry)
                pending_line_diagnostics[] -= 1
            end
        elseif entry isa LineActionEntry
            entry.hook_index in active_hooks || continue
            _flush_fused_segment!(segments, fused, task_diagnostics, luminosity_tracking)
            push!(segments, ActionSegment(entry.action))
        end
    end
    return nothing
end

function _flush_fused_segment!(segments, fused, task_diagnostics::Bool=false,
                              luminosity_tracking::Symbol=:isolated)
    isempty(fused) && return nothing
    elems = Tuple(fused)
    if task_diagnostics && luminosity_tracking === :fused
        beams = _strong_beams_of(elems)
        if !isempty(beams)
            push!(segments, LuminousFusedSegment(elems, beams))
            empty!(fused)
            return nothing
        end
    end
    push!(segments, FusedSegment(elems))
    empty!(fused)
    return nothing
end

# `_collect_strong_beams!` / `_descend_strong_beams!`, the wrapper-aware
# collector this walk and the hidden count are built on, live in
# src/track/strong_beam_track.jl since fix M (2026-10-18): the CUDA
# wrapped-strong-beam launch there needs the same line-ordered walk to hand
# each beam its luminosity, and the track layer must not reach into this one.

"""Strong beams in `elems`, wrapper-aware, in line order (the walk over the
heterogeneous tuple unrolled, `_foreach_unrolled`: a `for` boxed it per
element, 190 kB per call on a 40-element line of eight types, U9-4)."""
function _strong_beams_of(elems::Tuple)
    acc = Any[]
    _foreach_unrolled(e -> _collect_strong_beams!(acc, e), elems)
    return Tuple(acc)
end

"""The hidden strong beams of a compiled line, `_hidden_strong_beam_count`
summed over it unrolled (`sum(f, elems)` boxed the tuple per element, U9-4)."""
function _count_hidden_strong_beams(elems::Tuple)
    total = Ref(0)
    _foreach_unrolled(e -> (total[] += _hidden_strong_beam_count(e); nothing), elems)
    return total[]
end

"""
    _hidden_strong_beam_count(elem) -> Int

Strong beams the top-level scan in `_execute_tracking_task!` cannot see, because
`e isa ThinStrongBeam` is false for a WRAPPED element. Four wrappers hide one:
`CompositeLine` (a sub-line), `MisalignedElement` (any alignment parameter set),
`RefTilted` (a reference tilt) and `TurnModulated` (a turn-by-turn modulation
rule; no strong beam declares one today, the method keeps the walk structural
rather than by hand list). The same recursion already exists for
tracking methods -- `_inner_method` walks `MisalignedElement` and `RefTilted`
(`src/elements/ref_tilt.jl`) -- and this is that walk for luminosity ownership.

A top-level, unwrapped strong beam is not hidden and counts zero.

Misalignment is the likelier of the four in practice: a strong beam needs only
`x_offset` set to become a `MisalignedElement`, with no sub-line anywhere in
sight (measured 2026-09-07: `visible=1` plain, `visible=0` with `x_offset`).
"""
_hidden_strong_beam_count(elem) = 0
_hidden_strong_beam_count(elem::Union{MisalignedElement,RefTilted,TurnModulated}) =
    _strong_beam_units(elem.inner)
function _hidden_strong_beam_count(elem::CompositeLine)
    total = 0
    for op in elem.ops
        total += _strong_beam_units(op)
    end
    return total
end

"""One if this op IS a strong beam, else whatever it hides."""
_strong_beam_units(e) =
    e isa Union{ThinStrongBeam,GaussianStrongBeam} ? 1 : _hidden_strong_beam_count(e)

requires_isolated_tracking(elem) = false
requires_isolated_tracking(elem::Union{ThinStrongBeam,GaussianStrongBeam}) = true

# `sink` is the turn-modulation series recorder of the line being tracked
# (`_turn_modulation_sink`; `nothing` when the run does not record), handed to
# the recording form of the pure hook in every element-carrying segment; the
# plan's segments run in line order, so the recorder meets the modulated
# elements in the order the provenance lists them. Both the weak-strong general
# loop and the strong-strong loop reach the segments through here.
# `reference` is the window's LIVE reference on a `ReferenceRamp`'s prepared
# route (API migration stage 6, ruling 37): a numeric `ReferenceParticle`, the
# program's record for `ctx.turn`, handed to `_prepare_line` instead of
# `update_line` so the prepared cavities rebuild their nominal from it before
# their noise realises; `nothing` (every other run, the strong-strong loop
# included) is the plain `update_line` path, unchanged.
#
# The segments are walked UNROLLED (`_foreach_unrolled`, the U9-4 pattern):
# `for segment in plan` over a plan of mixed segment types took each segment by
# a runtime index and boxed it every turn, an `ActionSegment` as a copy of its
# whole action. That copy is the prepared ramp route's "16 bytes per turn"
# (owner decision 5, 2026-12-05): the ramp's `epochs` field (review lead R6-1)
# grew the boxed `ActionSegment{ScheduledAction{ReferenceRamp,...}}` from 120 to
# 128 bytes and its allocation by one GC size class, 272 -> 288 bytes measured,
# on every route of a ramped line. Unrolled, no segment is boxed.
function _execute_tracking_plan_turn!(rep, plan::Tuple, policy, ctx; stream=nothing, sink=nothing,
                                      reference=nothing)
    _foreach_unrolled(segment -> _execute_tracking_segment_turn!(rep, segment, policy, ctx; stream=stream,
                                                                 sink=sink, reference=reference), plan)
    return nothing
end

# The segment's per-turn rebuild: the pure hook, or the reference-aware
# preparation when the loop hands a live reference.
@inline _segment_update(elems::Tuple, ctx, sink, ::Nothing) = update_line(elems, ctx, sink)
@inline _segment_update(elems::Tuple, ctx, sink, ref::ReferenceParticle{Float64}) = _prepare_line(elems, ctx, sink, ref)
@inline _segment_update(elem, ctx, sink, ::Nothing) = update(elem, ctx, sink)
@inline _segment_update(elem, ctx, sink, ref::ReferenceParticle{Float64}) = _prepare(elem, ctx, sink, ref)

# The per-turn update is PURE (design 4.4): read the segment's tuple out of its
# `Ref`, rebuild it with `update_line`, store the rebuilt tuple back for the
# next turn, and track the rebuilt one. The stored tuple is what carries a
# stateful rule's successor from turn to turn. The rebuild happens on the host
# BEFORE the tracking call converts anything for a device, so the draws the
# sink records are the host-side values on every backend.
function _execute_tracking_segment_turn!(rep, segment::FusedSegment, policy, ctx;
                                        stream=nothing, sink=nothing, reference=nothing)
    elems = _segment_update(segment.elements[], ctx, sink, reference)
    segment.elements[] = elems
    _track_fused_runtime!(rep, elems, policy, ctx, stream)
    return nothing
end

function _execute_tracking_segment_turn!(rep, segment::LuminousFusedSegment, policy, ctx;
                                        stream=nothing, sink=nothing, reference=nothing)
    elems = _segment_update(segment.elements[], ctx, sink, reference)
    segment.elements[] = elems
    _track_fused_luminous!(rep, elems, segment.beams, policy, ctx)
    return nothing
end

function _execute_tracking_segment_turn!(rep, segment::IsolatedSegment, policy, ctx;
                                        stream=nothing, sink=nothing, reference=nothing)
    elem = _segment_update(segment.element[], ctx, sink, reference)
    segment.element[] = elem
    _track_isolated_runtime!(rep, elem, policy, ctx, stream)
    return nothing
end

function _execute_tracking_segment_turn!(rep, segment::ObserverSegment, policy, ctx;
                                        stream=nothing, sink=nothing, reference=nothing)
    _synchronize_segment_stream(stream)
    run_observers!((segment.observer,), ctx, rep)
    return nothing
end

function _execute_tracking_segment_turn!(rep, segment::ActionSegment, policy, ctx;
                                        stream=nothing, sink=nothing, reference=nothing)
    _synchronize_segment_stream(stream)
    run_actions!((segment.action,), ctx, rep)
    return nothing
end

"""
    _track_fused_luminous!(rep, elems, beams, policy, ctx)

One fused pass that also produces each strong beam's luminosity.

THE REDUCTION IS THE ISOLATED PATH'S, UNCHANGED -- the fixed `_REDUCTION_CHUNKS`
partition of `_mp_chunk_grid`, cut as `_mp_chunk_local_bounds` documents (the
global partition through the shard offset under a chunk-aligned shard, the
local range's under a balanced one that is not), one scalar partial per chunk,
folded by `_mp_chunk_fold` in chunk order. That is deliberate and it is what makes this
route's number bit-identical to the isolated route's: thread-count invariance
and the MPI shard semantics are properties of THAT partition and THAT fold
order, so reusing them preserves both by construction rather than by argument.
Measured on landing: `===` on the folded Float64, and coordinates bit-identical.

It also means this loop must NOT use the fused path's own membership
(`worker:nworkers:length(rep)`, strided and sized by the thread count). That
shape is exactly what made `last_luminosity` thread-count dependent before, and
the comment on `_track_thin_strong_beam!` records it being removed for that
reason.
"""
function _track_fused_luminous!(rep, elems, beams, policy, ctx)
    mask = active_live_mask()
    grid = _mp_chunk_grid(rep)
    nbeams = length(beams)
    partials = zeros(eltype(rep.x), grid.local_chunks, nbeams)
    _run_logical_workers(grid.local_chunks) do chunk, _
        first_i, last_i = _mp_chunk_local_bounds(grid, chunk)
        acc = ntuple(_ -> zero(eltype(rep.x)), nbeams)
        for index in first_i:last_i
            @inbounds begin
                coords, lums = fusedTrackLuminous(mask, ctx, elems,
                                                  ctx.index_offset + index, rep[index]...)
                rep[index] = coords
                acc = ntuple(k -> acc[k] + lums[k], nbeams)
            end
        end
        for k in 1:nbeams
            @inbounds partials[chunk, k] = acc[k]
        end
    end
    for k in 1:nbeams
        beams[k].last_luminosity = _mp_chunk_fold(@view(partials[:, k]), grid.first_chunk)
    end
    return nothing
end

function _track_fused_runtime!(rep, elems, policy, ctx, stream)
    if policy isa ResolvedCUDAExecutionPolicy && stream !== nothing
        track!(rep, elems, 1, policy, ctx; stream=stream)
    else
        track!(rep, elems, 1, policy, ctx)
    end
    return nothing
end

function _track_isolated_runtime!(rep, elem, policy, ctx, stream)
    _record_execution!(:isolated_tracking, backend_type(policy),
                       (element=Symbol(nameof(typeof(elem))), turn=ctx.turn,
                        stream=stream === nothing ? :default : :explicit))
    if policy isa ResolvedCUDAExecutionPolicy && stream !== nothing
        track!(rep, elem, 1, policy; stream=stream)
    else
        track!(rep, elem, 1, policy)
    end
    return nothing
end

function _synchronize_segment_stream(stream)
    if stream !== nothing && _HAS_CUDA
        CUDA.synchronize(stream)
    end
    return nothing
end

# Same contract as finalize_observers!: every in-line observer is finalized
# even when an earlier one throws, and the first error surfaces afterwards
# (audit part 7, T7).
function _finalize_line_observers!(entries::Tuple)
    # A `Ref`, not a rebound local: the unrolled walk hands a closure each
    # entry, and a captured variable it rebinds would be a `Core.Box`.
    first_error = Ref{Any}(nothing)
    _foreach_unrolled(entries) do entry
        entry isa LineObserverEntry || return nothing
        try
            finalize_observer!(entry.observer.observer)
        catch e
            first_error[] === nothing && (first_error[] = e)
        end
        return nothing
    end
    first_error[] === nothing || throw(first_error[])
    return nothing
end



