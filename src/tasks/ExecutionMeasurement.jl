export measure_execution, best, ExecutionMeasurement, ExecutionVariantMeasurement, ExecutionRanking

# ---------------------------------------------------------------------------
# The execution measurement (plan step 8, owner decision 3 of 2026-12-05,
# docs/history/owner_decisions_2026_12_05.md): `measure_execution` runs a task
# under several execution policies, ON COPIES, and reports what each costs and
# whether its result equals the first's; `best` ranks the report for a planned
# run length. It is never called from `execute!` (the suite's tripwire reads
# every caller through the parser): a measurement is a question asked beside a
# run, not a mode of one.
# ---------------------------------------------------------------------------

"""
    ExecutionVariantMeasurement

One variant's row of an [`ExecutionMeasurement`](@ref): its `label`, the
`policy` as given, the `backend` its copies ran on and whether that moved the
storage from the caller's (`storage_moved`), the resolved policy entries for
the copy (`configuration`, as `configuration_report(policy, rep)` gives them)
and the receipts its first call recorded (`receipts`); the timings in seconds:
`first_call_seconds` (the first call of a fresh task copy: the task's compile,
the plan and any code this process had not compiled yet, plus the turns),
`compile_seconds` (`first_call_seconds` minus the median steady call, as
measured, possibly negative within the noise), `jit_seconds` (the part of the
first call Julia itself reports as compilation, `@timed`'s `compile_time`;
device code generation may not appear in it), `call_seconds` (each steady
call), `turn_seconds` (`median`, `min`, `q25`, `q75`, `max` of the steady calls
divided by the turns); `allocated_bytes`, the least host allocation of the
steady calls; `repeat_stable`, whether every steady call ended bitwise where
the first call ended; `comparison`, one row per beam and coordinate against
the first variant (`beam`, `coordinate`, `bitwise`, `max_ulps` -- the largest
absolute difference over the finite pairs in units of `eps` at the reference
coordinate's largest finite magnitude, in the coordinate's own type --
`fraction_differing` and `nonfinite_mismatch`, the particles finite in one and
not the other); `matches` and `match_reason`, the judgement (see
[`measure_execution`](@ref)).
"""
struct ExecutionVariantMeasurement
    label::String
    policy::AbstractExecutionPolicy
    backend::DataType
    storage_moved::Bool
    configuration::Tuple
    receipts::Vector{ExecutionAuditReceipt}
    first_call_seconds::Float64
    compile_seconds::Float64
    jit_seconds::Float64
    call_seconds::Vector{Float64}
    turn_seconds::NamedTuple{(:median, :min, :q25, :q75, :max),NTuple{5,Float64}}
    allocated_bytes::Int
    repeat_stable::Bool
    comparison::Vector{Any}
    matches::Bool
    match_reason::String
end

"""
    ExecutionMeasurement

What [`measure_execution`](@ref) returns: `task` (the task kind's name),
`turns`, `repeats`, `start_turn` (the caller's task position every call ran
from), `particles` (per beam), `eltype` (the coordinates' type), `match_rule`
(`"bitwise"` or the rule's `repr`), `variants` (one
[`ExecutionVariantMeasurement`](@ref) each, in the order given; the first is
the reference) and `environment` (Julia threads, the load average before and
after, the CUDA device's name when a variant used one). `show` prints the table;
[`best`](@ref) ranks it.
"""
struct ExecutionMeasurement
    task::Symbol
    turns::Int
    repeats::Int
    start_turn::Int64
    particles::Vector{Int}
    eltype::DataType
    match_rule::String
    variants::Vector{ExecutionVariantMeasurement}
    environment::NamedTuple
end

"""
    ExecutionRanking

What [`best`](@ref) returns: `planned_turns`; `ranked`, the matching variants
best first, each `(rank, label, policy, score_seconds, compile_seconds,
turn_seconds)` with `score_seconds = max(compile_seconds, 0) + planned_turns *
turn_seconds` (the median per turn); `excluded`, each `(label, reason)` for a
variant whose result did not match; and the winner's `label` and `policy`.
Equal scores share a rank and keep the report's order.
"""
struct ExecutionRanking
    planned_turns::Int
    ranked::Vector{Any}
    excluded::Vector{Any}
    label::String
    policy::AbstractExecutionPolicy
end

# ---------------------------------------------------------------------------
# What a copy is: one rule per task field, keyed by field name, so a field added
# to a task without a rule here is refused at the copy (an internal error, by
# name) and by the suite's coverage tripwire, instead of being copied by an
# accident of a default. The rules:
#   :variant   the variant's policy
#   :artifact  the throwaway in-memory artifact (or nothing when the task has none)
#   :share     the object itself: immutable values, and the machine and source
#              lattices, which the copy reads and never mutates
#   :deepcopy  a deep copy through ONE identity table per task copy, so an
#              object reachable from two fields (an observer in the line and in
#              the hooks) stays one object in the copy; the lattices map to
#              themselves and the task's artifact to the throwaway
#   :position  the caller's turn, in a Ref of the copy's own
#   :fresh     the state the constructor gives (empty caches, plans, timings,
#              loss records, reset and tune state, an idle guard)
#   :fresh_owner  the constructor's empty loss-record owner (a WeakRef to nothing)
# ---------------------------------------------------------------------------
const _MEASURE_COPY_RULE_KINDS = (:variant, :artifact, :share, :deepcopy, :position, :fresh, :fresh_owner)

_measure_copy_rules(::Type{<:TrackingTask}) = (
    elements=:deepcopy, policy=:variant, actions=:deepcopy, observers=:deepcopy,
    contracts=:deepcopy, analyses=:deepcopy, next_turn=:position, runtime_entries_cache=:fresh,
    plan_cache=:fresh, loss_report=:share, loss_record=:fresh, artifact=:artifact,
    loss_owner=:fresh_owner, record_turn_times=:share, turn_times=:fresh,
    luminosity_tracking=:share, reported_sharing=:deepcopy, phase_space_reset=:fresh,
    particle_tunes=:fresh, execution_guard=:fresh, machine=:share,
    description_boundaries=:deepcopy, machine_snapshot_cache=:fresh,
    has_accelerating_cavity=:share, source_lattice=:share)

_measure_copy_rules(::Type{<:StrongStrongTask}) = (
    line1=:deepcopy, line2=:deepcopy, policy=:variant, default_poisson_solver=:deepcopy,
    artifact=:artifact, diagnostics=:deepcopy, loss_report=:share, turn_times=:fresh,
    pic_phase_times=:fresh, next_turn=:position, runtime_entries_cache1=:fresh,
    runtime_entries_cache2=:fresh, plan_cache1=:fresh, plan_cache2=:fresh, runtime_cache=:fresh,
    loss_records=:fresh, loss_owners=:fresh_owner, reported_sharing=:deepcopy, machine=:share,
    description_boundaries=:deepcopy, machine_snapshot_cache=:fresh, source_lattices=:share,
    execution_guard=:fresh, placed_observers=:deepcopy)

# The fields of `T` the rules miss, the rule names that are no field of `T`, and the rules of
# no known kind: all empty for a complete table (the copy refuses otherwise; the suite holds it).
function _measure_copy_rule_gaps(::Type{T}, rules::NamedTuple=_measure_copy_rules(T)) where {T}
    fields = fieldnames(T)
    return (missing=Symbol[f for f in fields if !haskey(rules, f)],
            extra=Symbol[k for k in keys(rules) if !(k in fields)],
            unknown=Symbol[k for k in keys(rules) if !(rules[k] in _MEASURE_COPY_RULE_KINDS)])
end

_measure_fresh(::Base.RefValue{Any}) = Ref{Any}(nothing)
_measure_fresh(d::AbstractDict) = empty(d)
_measure_fresh(v::AbstractVector) = empty(v)
_measure_fresh(::Threads.Atomic{Int}) = Threads.Atomic{Int}(0)
_measure_fresh(t::Tuple) = map(_measure_fresh, t)
_measure_fresh_owner(::Base.RefValue{Any}) = Ref{Any}(WeakRef(nothing))
_measure_fresh_owner(t::Tuple) = map(_measure_fresh_owner, t)

_measure_lattices(task::TrackingTask) = (task.source_lattice,)
_measure_lattices(task::StrongStrongTask) = task.source_lattices

"""
    _measure_throwaway_artifact(art) -> RunArtifact or nothing

The copy's artifact: `nothing` when the task has none, else an in-memory
artifact with the task's options (`capacity`, `record_turn_modulation`,
`machine_snapshot`) that writes nothing to disk, path-less so it cannot be
saved to the task's path by default, and `append = false`, so each call of the
copy discards the previous call's image (a task's `append = true` continues a
file this copy never reads).
"""
_measure_throwaway_artifact(::Nothing) = nothing
_measure_throwaway_artifact(art::RunArtifact) =
    RunArtifact(; storage=:memory, append=false, capacity=art.capacity,
                record_turn_modulation=art.record_turn_modulation, machine_snapshot=art.machine_snapshot)

"""
    _measure_task_copy(task, policy) -> task copy

The copy one variant runs: every field of `task` by its rule
(`_measure_copy_rules`), the variant's `policy`, a throwaway in-memory
artifact. The caller's task is read, never written.
"""
function _measure_task_copy(task::T, policy::AbstractExecutionPolicy) where {T<:AbstractTask}
    rules = _measure_copy_rules(T)
    gaps = _measure_copy_rule_gaps(T, rules)
    (isempty(gaps.missing) && isempty(gaps.extra) && isempty(gaps.unknown)) || throw(ArgumentError(
        "measure_execution: the copy rules of $(nameof(T)) do not match its fields (missing $(gaps.missing), " *
        "extra $(gaps.extra), of no known kind $(gaps.unknown)); an internal error: give every field a rule in " *
        "_measure_copy_rules"))
    artifact = _measure_throwaway_artifact(task.artifact)
    seen = IdDict{Any,Any}()
    task.artifact === nothing || (seen[task.artifact] = artifact)
    for lattice in _measure_lattices(task)
        lattice === nothing || (seen[lattice] = lattice)
    end
    if task.machine !== nothing
        for lattice in task.machine.lattices
            seen[lattice] = lattice
        end
    end
    values = Any[]
    for name in fieldnames(T)
        rule = rules[name]
        v = getfield(task, name)
        push!(values, rule === :variant ? policy :
                      rule === :artifact ? artifact :
                      rule === :share ? v :
                      rule === :deepcopy ? Base.deepcopy_internal(v, seen) :
                      rule === :position ? Ref{Int64}(v[]) :
                      rule === :fresh ? _measure_fresh(v) :
                      _measure_fresh_owner(v))
    end
    return T(values...)
end

# ---------------------------------------------------------------------------
# The beams: each call of each variant tracks fresh copies, built outside the
# timed window on the variant's storage (a variant whose backend differs from
# the caller's storage tracks a moved copy; `storage_moved` says so), every
# field of the beam record carried (`_beam_with_rep`).
# ---------------------------------------------------------------------------
_measure_storage(beam::Beam) = _infer_backend(beam.rep)
_measure_storage(rep::Phase6DRep) = _infer_backend(rep)
_measure_rep(beam::Beam) = beam.rep
_measure_rep(rep::Phase6DRep) = rep

function _measure_rep_copy(rep::Phase6DRep, ::Type{B}) where {B<:AbstractExecutionBackend}
    _infer_backend(rep) === B && return Phase6DRep(map(copy, coordinate_arrays(rep))...)
    return _contract_rep_for_backend(rep, B)
end
# On the variant's CUDA device when it names one (the copy is allocated there), else where it is.
function _measure_on_device(f::F, policy::AbstractExecutionPolicy) where {F}
    (policy isa CUDAExecutionPolicy && policy.device !== nothing) || return f()
    return CUDA.device!(f, policy.device)
end
_measure_beam_copy(beam::Beam, ::Type{B}) where {B} = _beam_with_rep(beam, _measure_rep_copy(beam.rep, B), B)
_measure_beam_copy(rep::Phase6DRep, ::Type{B}) where {B} = _measure_rep_copy(rep, B)

_measure_synchronize(::Type{CPUThreadsBackend}) = nothing
_measure_synchronize(::Type{CUDABackend}) = (CUDA.synchronize(); nothing)

# The six coordinates of each beam on the host, for the comparison and the digest.
_measure_host(beams::Tuple) = Tuple(map(a -> Array(a), coordinate_arrays(_measure_rep(b))) for b in beams)
function _measure_release!(beams::Tuple)
    for b in beams, a in coordinate_arrays(_measure_rep(b))
        a isa CUDA.CuArray && CUDA.unsafe_free!(a)
    end
    return nothing
end
_measure_bits(a::AbstractVector{Float64}) = reinterpret(UInt64, a)
_measure_bits(a::AbstractVector{Float32}) = reinterpret(UInt32, a)
_measure_bits(a::AbstractVector) = a
_measure_digest(host) = hash(Tuple(Tuple(_measure_bits(a) for a in beam) for beam in host))

const _MEASURE_COORDINATES = (:x, :px, :y, :py, :z, :pz)

"""
    _measure_compare(reference, host) -> Vector of rows

Per beam and coordinate, `host` against `reference` (both host arrays): bitwise
(`===` per element, so `-0.0` differs from `0.0`), the largest absolute
difference over pairs finite in both in units of `eps(T(scale))` with `scale`
the reference coordinate's largest finite magnitude (`nextfloat(zero(T))` when
that is zero), the fraction of particles not bitwise equal, and the count
finite in one and not the other.
"""
function _measure_compare(reference, host)
    rows = Any[]
    for (b, (ref_beam, got_beam)) in enumerate(zip(reference, host))
        for (k, (a, c)) in enumerate(zip(ref_beam, got_beam))
            T = eltype(a)
            scale = 0.0
            maxdiff = 0.0
            differing = 0
            nonfinite = 0
            for i in eachindex(a, c)
                x, y = a[i], c[i]
                isfinite(x) && (scale = max(scale, abs(Float64(x))))
                x === y && continue
                differing += 1
                if isfinite(x) && isfinite(y)
                    maxdiff = max(maxdiff, abs(Float64(x) - Float64(y)))
                elseif isfinite(x) != isfinite(y)
                    nonfinite += 1
                end
            end
            unit = scale > 0 ? Float64(eps(T(scale))) : Float64(nextfloat(zero(T)))
            push!(rows, (beam=b, coordinate=_MEASURE_COORDINATES[k], bitwise=differing == 0,
                         max_ulps=maxdiff / unit, fraction_differing=isempty(a) ? 0.0 : differing / length(a),
                         nonfinite_mismatch=nonfinite))
        end
    end
    return rows
end

# The judgement of one variant's comparison rows: bitwise without a rule; the rule's verdict on every row
# with one (a rule must answer a Bool, refused by name otherwise).
function _measure_judge(rows, rule)
    if rule === nothing
        all(r -> r.bitwise, rows) && return (true, "bitwise equal to the reference")
        bad = [r for r in rows if !r.bitwise]
        worst = bad[argmax([r.max_ulps for r in bad])]
        return (false, "not bitwise equal to the reference and no match_rule was given: " *
                       "$(length(bad)) of $(length(rows)) coordinates differ (largest: beam $(worst.beam) " *
                       "$(worst.coordinate), $(round(worst.max_ulps; sigdigits=3)) ulps of scale, " *
                       "$(round(100 * worst.fraction_differing; sigdigits=3))% of particles)")
    end
    refused = Any[]
    for r in rows
        verdict = rule(r)
        verdict isa Bool || throw(ArgumentError(
            "measure_execution: match_rule must answer true or false for a comparison row; it answered " *
            "$(repr(verdict)) for beam $(r.beam) $(r.coordinate)"))
        verdict || push!(refused, r)
    end
    isempty(refused) && return (true, "accepted by match_rule on every coordinate")
    return (false, "refused by match_rule at " *
                   join(("beam $(r.beam) $(r.coordinate) ($(round(r.max_ulps; sigdigits=3)) ulps)" for r in refused), ", "))
end

# D15 of docs/design/gpu_line_segments.md (unit SG): with no `match_rule`, a CUDA variant of a TrackingTask
# that differs from the reference ONLY in `CUDALaunchConfig.segments` and is not bitwise is the CUDA split
# class's question, not a mismatch. Every field of the two policies and of their launch configurations but
# `segments` is compared, read from the types' fields, so a field added to either is compared with no edit
# here. A given `match_rule` is the caller's and is applied as it is.
function _measure_split_variant(task, reference, policy, match_rule, comparison)
    (match_rule === nothing && task isa TrackingTask) || return false
    (reference isa CUDAExecutionPolicy && policy isa CUDAExecutionPolicy) || return false
    all(r -> r.bitwise, comparison) && return false
    return _measure_same_fields(reference, policy, :launch) &&
           _measure_same_fields(reference.launch, policy.launch, :segments) &&
           reference.launch.segments != policy.launch.segments
end
_measure_same_fields(a, b, skip::Symbol) = all(f -> f === skip || getfield(a, f) == getfield(b, f), fieldnames(typeof(a)))

# The split class's verdict on a segment variant (D15): `_cuda_split_judgement` (src/track/Track.jl) on the
# variant's first call against the reference's, the line keyed from the variant's copy (which has run, so its
# compiled line is read, never recompiled), the caller's beam as it was before the measurement, the global RNG
# state. At the class's point (a point line, at most `_CUDA_SPLIT_TURNS` turns from turn 0 against the one
# kernel, the point's beam and RNG): within the bound a match, beyond it excluded. Off the point the numbers are
# a diagnostic, NOT JUDGED, and the variant stays a match whose reason carries the note, so `best` ranks it with
# the note (the coordinator's default for the owner's question Q6); a particle finite on one side only is no
# rounding difference and is excluded wherever it happens.
function _measure_judge_split(copy_task, reference_policy, beams, reference, host, comparison, turns, start)
    lost = sum(r -> r.nonfinite_mismatch, comparison)
    lost == 0 || return (false, "a segment variant (D15) with $(lost) value(s) finite on one side only: not a " *
                                "rounding difference of a cut launch")
    rep0 = _measure_rep(first(beams))
    initial = Phase6DRep((Array(a) for a in coordinate_arrays(rep0))...)
    agreement = _cross_backend_agreement(Phase6DRep(host[1]...), Phase6DRep(reference[1]...))
    judgement = _cuda_split_judgement(agreement; elements=copy_task, turns=turns, beam=initial,
                                      rng=(seed=global_rng_seed(), method=global_rng_method()))
    off = String[]
    start == 0 || push!(off, "a window from turn $(start) (the class was measured from turn 0)")
    reference_policy.launch.segments === :auto || push!(off,
        "a reference that is itself cut ($(reference_policy.launch.segments)); the class compares a cut launch " *
        "with the one kernel")
    judgement.judged && isempty(off) && return (isempty(judgement.violations), "the CUDA split class (D15): " * judgement.note)
    note = judgement.judged ?
        "NOT JUDGED (" * join(off, "; ") * "); the split differs from the reference, a diagnostic" :
        (isempty(off) ? judgement.note : replace(judgement.note, "NOT JUDGED (" => "NOT JUDGED (" * join(off, "; ") * "; "; count=1))
    return (true, "the CUDA split class (D15): " * note * "; ranked by `best` with this note (D15, Q6)")
end

# ---------------------------------------------------------------------------
# The arguments, judged before anything is resolved, copied or run.
# ---------------------------------------------------------------------------
_measure_label(p::CPUThreadsExecutionPolicy) = "cpu threads=$(p.threads)"
# Every field of the launch configuration, read from its type, so a launch field added later (the
# GPU segments) names its variants apart without an edit here.
_measure_label(p::CUDAExecutionPolicy) =
    "cuda " * join(("$(f)=$(getfield(p.launch, f))" for f in fieldnames(typeof(p.launch))), " ") *
    (p.device === nothing ? "" : " device=$(p.device)")

function _measure_variant(i::Integer, v)
    label, policy = v isa Pair ? (v.first, v.second) : (nothing, v)
    label === nothing || label isa Union{AbstractString,Symbol} || throw(ArgumentError(
        "measure_execution: variant $(i)'s label is a $(typeof(label)); give a String or a Symbol, " *
        "\"name\" => policy"))
    policy isa AbstractExecutionPolicy || throw(ArgumentError(
        "measure_execution: variant $(i) is a $(typeof(policy)), not an execution policy; give " *
        "CPUThreadsExecutionPolicy(threads = ...) or CUDAExecutionPolicy(launch = CUDALaunchConfig(...)), " *
        "or \"name\" => policy"))
    policy isa MultiProcessExecutionPolicy && throw(ArgumentError(
        "measure_execution: variant $(i) is a MultiProcessExecutionPolicy, which this measurement does not " *
        "run: its copies live in one process and a rank count is fixed by the launcher. Measure " *
        "CPUThreadsExecutionPolicy(threads = ...) variants here, and a rank count by one launch per count"))
    policy isa Union{CPUThreadsExecutionPolicy,CUDAExecutionPolicy} || throw(ArgumentError(
        "measure_execution: variant $(i) is a $(nameof(typeof(policy))), which no task executes; give " *
        "CPUThreadsExecutionPolicy(threads = ...) or CUDAExecutionPolicy(launch = CUDALaunchConfig(...))"))
    if policy isa CUDAExecutionPolicy
        (_HAS_CUDA && CUDA.functional()) || throw(ArgumentError(
            "measure_execution: variant $(i) is a CUDAExecutionPolicy but CUDA is not functional in this " *
            "process; leave the CUDA variants out, or run on a machine with a GPU"))
    end
    return (label === nothing ? _measure_label(policy) : String(label), policy)
end

# A one-particle representation on the variant's storage: the resolution `execute!` performs, run on it
# before any copy is built, so a policy the storage refuses (a thread count above the device's limit, a
# device the copy cannot be on) is refused in execute!'s own words before anything runs.
function _measure_check_resolution(i::Integer, label::String, policy::AbstractExecutionPolicy)
    B = backend_type(policy)
    probe = _measure_on_device(policy) do
        _measure_rep_copy(Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [0.0]), B)
    end
    try
        _resolve_execution_policy(policy, probe)
    catch err
        err isa ArgumentError || rethrow()
        throw(ArgumentError("measure_execution: variant $(i) ($(label)): $(err.msg)"))
    end
    return nothing
end

function _measure_arguments(variants, turns, repeats, match_rule)
    variants === nothing && throw(ArgumentError(
        "measure_execution: give the variants to measure, variants = [policy, ...] or [\"name\" => policy, ...] " *
        "(the first is the reference every other variant's result is compared with)"))
    variants isa Union{Tuple,AbstractVector} || throw(ArgumentError(
        "measure_execution: variants must be a vector or tuple of execution policies (or \"name\" => policy " *
        "pairs); got a $(typeof(variants))"))
    isempty(variants) && throw(ArgumentError(
        "measure_execution: variants is empty; give at least one execution policy (the first is the reference " *
        "every other variant's result is compared with)"))
    (turns isa Integer && !(turns isa Bool) && turns >= 1) || throw(ArgumentError(
        "measure_execution: turns must be an integer of at least 1; got $(repr(turns))"))
    (repeats isa Integer && !(repeats isa Bool) && repeats >= 1) || throw(ArgumentError(
        "measure_execution: repeats must be an integer of at least 1; got $(repr(repeats))"))
    match_rule === nothing || applicable(match_rule, (beam=1, coordinate=:x, bitwise=true, max_ulps=0.0,
                                                       fraction_differing=0.0, nonfinite_mismatch=0)) ||
        throw(ArgumentError(
            "measure_execution: match_rule must be nothing (bitwise) or a function of one comparison row " *
            "(beam, coordinate, bitwise, max_ulps, fraction_differing, nonfinite_mismatch) answering true or " *
            "false; got a $(typeof(match_rule))"))
    parsed = [_measure_variant(i, v) for (i, v) in enumerate(variants)]
    labels = first.(parsed)
    for (i, l) in enumerate(labels)
        j = findfirst(==(l), labels)
        j == i || throw(ArgumentError(
            "measure_execution: variants $(j) and $(i) have the same label $(repr(l)); label them apart, " *
            "\"name\" => policy"))
    end
    for (i, (label, policy)) in enumerate(parsed)
        _measure_check_resolution(i, label, policy)
    end
    return parsed
end

# ---------------------------------------------------------------------------
# The entry points: the beam resolution of `execute!` for each task, then one body.
# ---------------------------------------------------------------------------
"""
    measure_execution(task; variants, turns = 1, repeats = 3, match_rule = nothing) -> ExecutionMeasurement
    measure_execution(task::TrackingTask, beam_or_rep; ...)
    measure_execution(task::StrongStrongTask, beam1, beam2; ...)

Measure what `task` costs and gives under each execution policy in
`variants`, on copies: compile time, time per turn with its spread, host
allocations, and whether each variant's final coordinates match the first
variant's. Nothing the caller passed moves: the task, its hooks, its artifact
and the beams are left bitwise as they were, and nothing is written to disk.
Rank the result with [`best`](@ref). Never called by `execute!`.

**The beams** are the ones `execute!` would track for the same arguments: the
task's default (a source lattice's attached beam, resolved and refused exactly
as `execute!(task)` resolves it) or the beams given (`nothing` in a
strong-strong slot keeps that slot's default; a `TrackingTask` also takes a bare
`Phase6DRep`). `TrackingTask` and `StrongStrongTask` are measured; any other
task is refused by name.

**Variants** are a vector or tuple of execution policies, or of `"name" =>
policy` pairs (a `Symbol` name too); an unlabelled policy is named by its
fields (`"cpu threads=4"`, `"cuda threads=256 blocks=auto"`, every field of the
launch configuration). The first variant is the reference. Admitted:
`CPUThreadsExecutionPolicy` and `CUDAExecutionPolicy` (any launch
configuration). Refused by name before anything runs: an empty set, a
non-policy, a `MultiProcessExecutionPolicy` (its ranks are a launch, not a
copy), a `PlaceholderPolicy`, a CUDA variant without a functional device, a
policy `execute!` would refuse on the variant's storage, two variants of one
label, `turns < 1`, `repeats < 1`, and a `match_rule` that is not a function
of one comparison row. A variant whose backend differs from the caller's
storage tracks copies MOVED to its storage (`storage_moved = true`); the
caller's storage never moves.

**A copy** of the task is the task as its constructor would leave it at the
caller's turn: the element specs, hooks, solvers and line boundaries
deep-copied (one identity table per copy), the policy replaced by the
variant's, every cache, plan, loss record, timing, reset and particle-tune
state fresh, the turn the caller's (`task.next_turn`), the machine and the
source lattices shared (read, never written), and the artifact, when the task
has one, replaced by a path-less in-memory one with the same options
(`storage = :memory`, `append = false`), discarded with the copy. A beam copy
carries every field of the beam (its current reference included).

**The protocol**: each variant first runs once on a fresh task copy (its first
call: `first_call_seconds`, `jit_seconds`, the receipts, the result every
comparison reads); then `repeats` rounds, each running every variant once on
that variant's copy (compiled by its first call) with fresh beam copies, the
order rotated by one variant per round, so no variant always runs first or
last. Every call runs `turns` turns from the caller's turn (`start_turn =
task.next_turn[]`), so every call tracks the same turns; a CUDA call
synchronizes the device before its clock stops. The steady calls run with no
execution audit active (as an ordinary run does); the first call records its
receipts into an audit of its own, so the caller's audit, if any, receives
nothing. A call that fails (a launch the device rejects at run time, a
refusal of `execute!` on the copy) stops the measurement with its own error,
after an error log naming the variant; the caller's objects are untouched.

**Compile time** is `first_call_seconds` minus the median steady call. In one
process it is honest about what THIS process paid: a variant whose code an
earlier variant (or an earlier call) already compiled shows only the task's
own compile (the line's `compile_runtime`, the plans) and its `jit_seconds`
near zero. Compare cold compile costs in a fresh process per variant.

**The comparison** (per beam and coordinate, against the first variant's first
call): `bitwise`, `max_ulps`, `fraction_differing`, `nonfinite_mismatch` (see
[`ExecutionVariantMeasurement`](@ref)). `matches` is `true` only when every
coordinate is bitwise, unless `match_rule` is given: a function of one row
answering `true` or `false`, applied to every row (for example
`r -> r.max_ulps <= 4 && r.nonfinite_mismatch == 0`; a rounding class is
supplied this way). `repeat_stable` reports whether every steady call of the
variant ended bitwise where its first call did; it does not enter `matches`.

```julia
report = measure_execution(task, beam;
    variants = ["one" => CPUThreadsExecutionPolicy(threads = 1),
                "four" => CPUThreadsExecutionPolicy(threads = 4)],
    turns = 20, repeats = 5)
best(report; planned_turns = 100_000).policy
```
"""
function measure_execution end

const _MEASURE_DEFAULTS = (turns=1, repeats=3, match_rule=nothing)

function measure_execution(task::TrackingTask; variants=nothing, turns=_MEASURE_DEFAULTS.turns,
                           repeats=_MEASURE_DEFAULTS.repeats, match_rule=_MEASURE_DEFAULTS.match_rule)
    return measure_execution(task, nothing; variants=variants, turns=turns, repeats=repeats, match_rule=match_rule)
end
function measure_execution(task::TrackingTask, beam::Union{Nothing,Beam,Phase6DRep}; variants=nothing,
                           turns=_MEASURE_DEFAULTS.turns, repeats=_MEASURE_DEFAULTS.repeats,
                           match_rule=_MEASURE_DEFAULTS.match_rule)
    parsed = _measure_arguments(variants, turns, repeats, match_rule)
    beam === nothing || return _measure(task, (beam,), parsed, Int(turns), Int(repeats), match_rule)
    return _with_default_beam(task) do resolved
        _measure(task, (resolved,), parsed, Int(turns), Int(repeats), match_rule)
    end
end
function measure_execution(task::StrongStrongTask, beam1::Union{Nothing,Beam}=nothing,
                           beam2::Union{Nothing,Beam}=nothing; variants=nothing, turns=_MEASURE_DEFAULTS.turns,
                           repeats=_MEASURE_DEFAULTS.repeats, match_rule=_MEASURE_DEFAULTS.match_rule)
    parsed = _measure_arguments(variants, turns, repeats, match_rule)
    return _with_strong_strong_beams(task, beam1, beam2) do r1, r2, sources
        _refuse_strong_strong_pair(r1, r2, sources)
        _measure(task, (r1, r2), parsed, Int(turns), Int(repeats), match_rule)
    end
end
function measure_execution(task::AbstractTask, args...; kwargs...)
    given = "(" * join((string(typeof(a)) for a in args), ", ") * ")"
    task isa TrackingTask && throw(ArgumentError(
        "measure_execution(task::TrackingTask, ...) takes one Beam or Phase6DRep after the task, or none (the " *
        "task's default beam); got $(given)"))
    task isa StrongStrongTask && throw(ArgumentError(
        "measure_execution(task::StrongStrongTask, ...) takes two Beams after the task (nothing keeps a slot's " *
        "default), or none; got $(given)"))
    throw(ArgumentError(
        "measure_execution measures a TrackingTask or a StrongStrongTask; got a $(nameof(typeof(task)))"))
end
measure_execution(task, args...; kwargs...) = throw(ArgumentError(
    "measure_execution takes a task (a TrackingTask or a StrongStrongTask) first; got a $(typeof(task))"))

# One call of a copy on fresh beam copies: the copies built before the clock starts, the call and the
# device synchronization timed, the result gathered to the host and the copies released after it stops. A
# call that fails aborts the measurement with the failure itself, after an error log naming the variant (the
# failure's own stack does not say which policy ran).
function _measure_call(copy_task, beams::Tuple, label::String, policy, ::Type{B}, turns::Int,
                       start::Int64) where {B}
    copies = _measure_on_device(() -> map(b -> _measure_beam_copy(b, B), beams), policy)
    timed = try
        _measure_on_device(policy) do
            @timed begin
                execute!(copy_task, copies...; turns=turns, start_turn=start)
                _measure_synchronize(B)
            end
        end
    catch
        @error "measure_execution: variant $(repr(label)) ($(_measure_label(policy))) failed; the measurement " *
               "stops with its error. The caller's task and beams are untouched (the failure was on copies)."
        _measure_release!(copies)
        rethrow()
    end
    host = _measure_host(copies)
    _measure_release!(copies)
    return (seconds=timed.time, bytes=Int(timed.bytes), jit=timed.compile_time + timed.recompile_time, host=host)
end

function _measure_quantile(sorted::Vector{Float64}, p::Float64)
    n = length(sorted)
    n == 1 && return sorted[1]
    h = (n - 1) * p + 1
    lo = floor(Int, h)
    return lo >= n ? sorted[n] : sorted[lo] + (h - lo) * (sorted[lo+1] - sorted[lo])
end

function _measure(task::AbstractTask, beams::Tuple, parsed, turns::Int, repeats::Int, match_rule)
    start = task.next_turn[]
    storage = _measure_storage(first(beams))
    load_before = Sys.loadavg()
    n = length(parsed)
    copies = Any[]
    firsts = Any[]
    receipts = Vector{ExecutionAuditReceipt}[]
    for (label, policy) in parsed
        B = backend_type(policy)
        copy_task = _measure_task_copy(task, policy)
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            push!(firsts, _measure_call(copy_task, beams, label, policy, B, turns, start))
        end
        push!(copies, copy_task)
        push!(receipts, execution_receipts(audit))
    end
    reference = firsts[1].host
    digests = [_measure_digest(f.host) for f in firsts]
    calls = [Float64[] for _ in 1:n]
    bytes = [typemax(Int) for _ in 1:n]
    stable = trues(n)
    Base.ScopedValues.with(_ACTIVE_EXECUTION_AUDIT => nothing) do
        for round in 1:repeats, k in 0:(n-1)
            v = mod(round - 1 + k, n) + 1
            label, policy = parsed[v]
            call = _measure_call(copies[v], beams, label, policy, backend_type(policy), turns, start)
            push!(calls[v], call.seconds)
            bytes[v] = min(bytes[v], call.bytes)
            stable[v] &= _measure_digest(call.host) == digests[v]
        end
    end
    rows = ExecutionVariantMeasurement[]
    for (v, (label, policy)) in enumerate(parsed)
        B = backend_type(policy)
        sorted = sort(calls[v])
        steady = _measure_quantile(sorted, 0.5)
        per_turn = map(s -> s / turns, (median=steady, min=sorted[1], q25=_measure_quantile(sorted, 0.25),
                                        q75=_measure_quantile(sorted, 0.75), max=sorted[end]))
        comparison = _measure_compare(reference, firsts[v].host)
        matches, reason = v == 1 ? (true, "the reference (variant 1)") :
            _measure_split_variant(task, parsed[1][2], policy, match_rule, comparison) ?
                _measure_judge_split(copies[v], parsed[1][2], beams, reference, firsts[v].host, comparison, turns, start) :
                _measure_judge(comparison, match_rule)
        configuration = _measure_on_device(policy) do
            probe = _measure_rep_copy(Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [0.0]), B)
            configuration_report(policy, probe)
        end
        push!(rows, ExecutionVariantMeasurement(label, policy, B, B !== storage, configuration, receipts[v],
            firsts[v].seconds, firsts[v].seconds - steady, firsts[v].jit, calls[v], per_turn, bytes[v],
            stable[v], comparison, matches, reason))
    end
    rep1 = _measure_rep(first(beams))
    device = any(p -> p[2] isa CUDAExecutionPolicy, parsed) ? CUDA.name(CUDA.device()) : nothing
    environment = (julia_threads=Threads.nthreads(:default), load_average_before=load_before,
                   load_average_after=Sys.loadavg(), cuda_device=device)
    return ExecutionMeasurement(nameof(typeof(task)), turns, repeats, start,
        [length(_measure_rep(b)) for b in beams], eltype(rep1.x),
        match_rule === nothing ? "bitwise" : repr(match_rule), rows, environment)
end

"""
    best(report::ExecutionMeasurement; planned_turns) -> ExecutionRanking

Rank the variants of `report` for a run of `planned_turns` turns (an integer of
at least 1): the score of a variant is its compile time (clamped at zero) plus
`planned_turns` times its median time per turn, lowest first; equal scores
share a rank and keep the report's order. A variant whose result does not match
the reference (`matches == false`) is excluded with its reason shown; the
reference itself always matches, so a ranking is never empty. The result's
`policy` and `label` are the winner's.
"""
function best(report::ExecutionMeasurement; planned_turns)
    (planned_turns isa Integer && !(planned_turns isa Bool) && planned_turns >= 1) || throw(ArgumentError(
        "best: planned_turns must be an integer of at least 1; got $(repr(planned_turns))"))
    candidates = Any[]
    excluded = Any[]
    for v in report.variants
        if v.matches
            score = max(v.compile_seconds, 0.0) + planned_turns * v.turn_seconds.median
            # a NOT JUDGED segment variant (D15) is ranked with its note (Q6); every other entry's note is ""
            note = occursin("NOT JUDGED", v.match_reason) ? v.match_reason : ""
            push!(candidates, (label=v.label, policy=v.policy, score_seconds=score,
                               compile_seconds=v.compile_seconds, turn_seconds=v.turn_seconds.median, note=note))
        else
            push!(excluded, (label=v.label, reason=v.match_reason))
        end
    end
    isempty(candidates) && throw(ArgumentError(
        "best: no variant of the report matches its reference; every variant was excluded: " *
        join(("$(e.label): $(e.reason)" for e in excluded), "; ")))
    order = sortperm([c.score_seconds for c in candidates]; alg=Base.Sort.DEFAULT_STABLE)
    ranked = Any[]
    for (position, i) in enumerate(order)
        c = candidates[i]
        rank = position == 1 || c.score_seconds != ranked[end].score_seconds ? position : ranked[end].rank
        push!(ranked, merge((rank=rank,), c))
    end
    return ExecutionRanking(Int(planned_turns), ranked, excluded, ranked[1].label, ranked[1].policy)
end

_measure_ms(s::Real) = string(round(1.0e3 * s; sigdigits=4))

function Base.show(io::IO, ::MIME"text/plain", report::ExecutionMeasurement)
    println(io, "ExecutionMeasurement of a $(report.task): $(report.turns) turn(s) from turn $(report.start_turn), " *
                "$(report.repeats) repeat(s), $(join(report.particles, " + ")) particle(s) of $(report.eltype), " *
                "match rule $(report.match_rule)")
    println(io, "  label | backend | first call ms | compile ms | jit ms | per turn ms median [min, q25, q75, max] | " *
                "alloc bytes | repeat stable | matches")
    for v in report.variants
        t = v.turn_seconds
        println(io, "  ", v.label, " | ", nameof(v.backend), v.storage_moved ? " (moved)" : "", " | ",
                _measure_ms(v.first_call_seconds), " | ", _measure_ms(v.compile_seconds), " | ",
                _measure_ms(v.jit_seconds), " | ", _measure_ms(t.median), " [", _measure_ms(t.min), ", ",
                _measure_ms(t.q25), ", ", _measure_ms(t.q75), ", ", _measure_ms(t.max), "] | ",
                v.allocated_bytes, " | ", v.repeat_stable, " | ", v.matches,
                (!v.matches || occursin("(D15)", v.match_reason)) ? " ($(v.match_reason))" : "")
    end
    e = report.environment
    print(io, "  environment: $(e.julia_threads) Julia threads, load average $(e.load_average_before) before, " *
              "$(e.load_average_after) after", e.cuda_device === nothing ? "" : ", CUDA device $(e.cuda_device)")
end
Base.show(io::IO, report::ExecutionMeasurement) =
    print(io, "ExecutionMeasurement($(report.task), $(length(report.variants)) variants, $(report.turns) turns)")

function Base.show(io::IO, ::MIME"text/plain", ranking::ExecutionRanking)
    println(io, "ExecutionRanking for $(ranking.planned_turns) planned turns: best $(repr(ranking.label))")
    for r in ranking.ranked
        println(io, "  $(r.rank). ", r.label, ": score ", round(r.score_seconds; sigdigits=4), " s = compile ",
                round(max(r.compile_seconds, 0.0); sigdigits=4), " s + ", ranking.planned_turns, " x ",
                _measure_ms(r.turn_seconds), " ms", isempty(r.note) ? "" : " [$(r.note)]")
    end
    for e in ranking.excluded
        println(io, "  excluded: ", e.label, ": ", e.reason)
    end
end
Base.show(io::IO, ranking::ExecutionRanking) =
    print(io, "ExecutionRanking($(ranking.planned_turns) turns, best $(repr(ranking.label)))")
