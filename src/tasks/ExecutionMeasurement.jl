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
and the receipts one extra, untimed call recorded (`receipts`); the timings in
seconds: `first_call_seconds` (the variant's first call, on a fresh task copy as
every call is), `compile_seconds` (`first_call_seconds` minus the median timed
call: the code this process generated for the variant on that first call --
Julia's compilation, device code, process-wide tables built once -- as
measured, possibly negative within the noise; the task's own per-run setup is
in every call alike and so not in it), `jit_seconds` (`@timed`'s
`compile_time` of the first call: Julia's process-wide compile counter, which
may exceed `compile_seconds` and may miss device code generation),
`call_seconds` (each timed call), `turn_seconds` (`median`, `min`, `q25`,
`q75`, `max` of the timed calls divided by the turns; a call is a whole run of
`turns` turns on a fresh copy, its per-run setup included); `allocated_bytes`,
the least host allocation of the timed calls; `repeat_spread`, the variant's
own run-to-run spread: one row per beam and coordinate, the largest difference
of any timed call from the variant's first call by the comparison's metric
(all `bitwise` when the variant repeats bitwise); `comparison`, one row per
beam and coordinate against the first variant (`beam`, `coordinate`,
`bitwise`, `max_ulps` -- the largest absolute difference over the finite pairs
in units of `eps` at the reference coordinate's largest finite magnitude, in
the coordinate's own type -- `fraction_differing` and `nonfinite_mismatch`, the
particles finite in one and not the other); `matches`, `match_reason` and
`judged_by`, the judgement and the rule that made it (`:reference`,
`:bitwise`, `:run_spread`, `:match_rule`, `:split_class`,
`:split_class_not_judged`; see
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
    repeat_spread::Vector{Any}
    comparison::Vector{Any}
    matches::Bool
    match_reason::String
    judged_by::Symbol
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
turn_seconds, jit_seconds, note)` with `score_seconds = max(compile_seconds, 0) + planned_turns *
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
#   :preview   generator positions shared read-only. Each window forks
#              its own iterator states without reserving the caller's sources.
#   :position  the caller's turn, in a Ref of the copy's own
#   :fresh     the state the constructor gives (empty caches, plans, timings,
#              loss records, reset and tune state, an idle guard)
#   :fresh_owner  the constructor's empty loss-record owner (a WeakRef to nothing)
# ---------------------------------------------------------------------------
const _MEASURE_COPY_RULE_KINDS = (:variant, :artifact, :share, :deepcopy, :position, :preview, :fresh, :fresh_owner)

_measure_copy_rules(::Type{<:TrackingTask}) = (
    elements=:deepcopy, policy=:variant, actions=:deepcopy, observers=:deepcopy,
    contracts=:deepcopy, analyses=:deepcopy, next_turn=:position, turn_streams=:preview, runtime_entries_cache=:fresh,
    plan_cache=:fresh, loss_report=:share, loss_record=:fresh, artifact=:artifact,
    loss_owner=:fresh_owner, record_turn_times=:share, turn_times=:fresh, completed_window=:fresh,
    luminosity_tracking=:share, reported_sharing=:deepcopy, phase_space_reset=:fresh,
    particle_tunes=:fresh, execution_guard=:fresh, machine=:share,
    description_boundaries=:deepcopy, machine_snapshot_cache=:fresh,
    reference_program=:share, has_accelerating_cavity=:share, source_lattice=:share, reported_channel_clash=:deepcopy)

_measure_copy_rules(::Type{<:StrongStrongTask}) = (
    line1=:deepcopy, line2=:deepcopy, policy=:variant, default_poisson_solver=:deepcopy,
    artifact=:artifact, diagnostics=:deepcopy, loss_report=:share, turn_times=:fresh, completed_window=:fresh,
    pic_phase_times=:fresh, next_turn=:position, turn_streams=:preview, runtime_entries_cache1=:fresh,
    runtime_entries_cache2=:fresh, plan_cache1=:fresh, plan_cache2=:fresh, runtime_cache=:fresh,
    loss_records=:fresh, loss_owners=:fresh_owner, reported_sharing=:deepcopy, machine=:share,
    description_boundaries=:deepcopy, machine_snapshot_cache=:fresh, source_lattices=:share, reference_programs=:share,
    execution_guard=:fresh, placed_observers=:deepcopy)

# The fields of `T` the rules miss, the rule names that are no field of `T`, and the rules of
# no known kind: all empty for a complete table (the copy refuses otherwise; the suite holds it).
function _measure_copy_rule_gaps(::Type{T}, rules::NamedTuple=_measure_copy_rules(T)) where {T}
    fields = fieldnames(T)
    return (missing=Symbol[f for f in fields if !haskey(rules, f)],
            extra=Symbol[k for k in keys(rules) if !(k in fields)],
            unknown=Symbol[k for k in keys(rules) if !(rules[k] in _MEASURE_COPY_RULE_KINDS)])
end

_measure_fresh(::_WindowRecord) = _window_record()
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
artifact with the task's options (`capacity`, `record_turn_values`,
`machine_snapshot`) that writes nothing to disk, path-less so it cannot be
saved to the task's path by default, and `append = false`, so each call of the
copy discards the previous call's image (a task's `append = true` continues a
file this copy never reads).
"""
_measure_throwaway_artifact(::Nothing) = nothing
_measure_throwaway_artifact(art::RunArtifact) =
    RunArtifact(; storage=:memory, append=false, capacity=art.capacity,
                record_turn_values=art.record_turn_values, machine_snapshot=art.machine_snapshot,
                heartbeat=art.heartbeat)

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
                      rule === :preview ? _TurnStreams(v.token,true,copy(v.committed),copy(v.read)) :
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

# A preview changes storage deliberately. Carry the rounding state only
# from the actual particles being copied, and onto the variant's device.
# Window admission still checks the cursor and program and makes a private
# working copy, just as it does for the live task.
function _measure_ramp_history!(copy_task, task, copies, beams)
    for i in eachindex(beams)
        prior = task.turn_streams.ramps[i]
        prior === nothing && continue
        _same_ramp_storage(prior,coordinate_arrays(_measure_rep(beams[i]))) || continue
        storage = coordinate_arrays(_measure_rep(copies[i]))
        data = copyto!(similar(first(storage),_RampError,length(prior.data)), prior.data)
        copy_task.turn_streams.ramps[i] = merge(prior, (;data, owners=map(_coordinate_storage_owner,storage)))
    end
    return nothing
end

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

"""
    _MEASURE_SPREAD_FACTOR

How many times the reference's own run-to-run spread a variant may differ from
the reference by, per coordinate, when the reference does not repeat bitwise
(`_measure_judgement`): 4, the batch's x4 rule (the CUDA split class's bounds
are four times the measured residual, docs/design/gpu_line_segments.md). Two
independent runs of a noisy computation differ by up to about twice one run's
deviation; the spread is estimated from `repeats` calls, which can only
underestimate it; four covers both with room, and a coordinate the reference
repeats bitwise stays bitwise.
"""
const _MEASURE_SPREAD_FACTOR = 4

# The largest of two comparison-row sets, row by row (same beams and coordinates): how `_measure_runs` builds
# a variant's `repeat_spread`, each timed call's rows against the variant's first call merged in.
_measure_spread_merge(acc, rows) = isempty(acc) ? rows :
    Any[(beam=a.beam, coordinate=a.coordinate, bitwise=a.bitwise && r.bitwise, max_ulps=max(a.max_ulps, r.max_ulps),
         fraction_differing=max(a.fraction_differing, r.fraction_differing),
         nonfinite_mismatch=max(a.nonfinite_mismatch, r.nonfinite_mismatch)) for (a, r) in zip(acc, rows)]

"""
    _measure_judgement(rows, match_rule, reference_spread, variant_spread) -> (matches, reason, judged_by)

The judgement of a variant's comparison rows (not the reference's own, not a
segment variant, which D15 judges). A given `match_rule` decides
(`:match_rule`). Without one: when both runs repeat bitwise (every row of both
spreads bitwise), bitwise (`:bitwise`); when either does not, every coordinate
within `_MEASURE_SPREAD_FACTOR` times the LARGER of the two runs' own spreads
of that coordinate, with no more particles finite on one side only than the
larger of the two runs' own counts (`:run_spread`): a disagreement the size of
the computation's own noise is not a mismatch (the owner's direction of
2026-12-08), and a coordinate both runs repeat bitwise is held bitwise. The
larger of the two, not the reference's alone (reviewer R2's lead R2-11):
whichever run is noisier sets the noise two runs can differ by, so the verdict
on the same two runs does not depend on which is listed first (up to the
comparison's unit, the reference coordinate's largest magnitude, which two
runs within noise share to a few ulps).
"""
function _measure_judgement(rows, match_rule, reference_spread, variant_spread)
    if match_rule !== nothing || (all(r -> r.bitwise, reference_spread) && all(r -> r.bitwise, variant_spread))
        matches, reason = _measure_judge(rows, match_rule)
        return (matches, reason, match_rule === nothing ? :bitwise : :match_rule)
    end
    k = _MEASURE_SPREAD_FACTOR
    noise = _measure_spread_merge(reference_spread, variant_spread)
    bad = [(r, s) for (r, s) in zip(rows, noise)
           if r.max_ulps > k * s.max_ulps || r.nonfinite_mismatch > s.nonfinite_mismatch ||
              (s.bitwise && !r.bitwise)]
    worst = noise[argmax([s.max_ulps for s in noise])]
    said = "the larger of the two runs' own spreads over their timed calls reaches " *
           "$(round(worst.max_ulps; sigdigits=3)) ulps at beam $(worst.beam) $(worst.coordinate)"
    isempty(bad) && return (true, "within $(k)x the larger of the two runs' own run-to-run spreads on every " *
                                  "coordinate: " * said, :run_spread)
    return (false, "beyond $(k)x the larger of the two runs' own run-to-run spreads at " *
                   join(("beam $(r.beam) $(r.coordinate) ($(round(r.max_ulps; sigdigits=3)) ulps against " *
                         "$(k) x $(round(s.max_ulps; sigdigits=3))" *
                         (r.nonfinite_mismatch > s.nonfinite_mismatch ? ", $(r.nonfinite_mismatch) finite on one side only" : "") *
                         ")" for (r, s) in bad), ", ") * "; " * said, :run_spread)
end

"""
    _measure_knob_state() -> state
    _measure_restore_knobs!(state) -> Bool

The process-wide knob table, saved before a measured call and put back after
it, on every exit. A user action can move a static knob during a measured
window. Program advances do not assign global knobs. The state is every entry (the objects and their type, expression, value
and dependents) and the epoch. The restore acts only when the epoch moved
(every writer of the table bumps it): it puts every entry back as saved and
bumps the epoch once more, forward and never back, so every task compiled
under the moved values recompiles at its next `execute!` (the caller's
included, against the values it had). Returns whether it acted. Other
process-wide state an `execute!` writes is a cache whose contents do not
change a result (the CUDA occupancy and segment-plan tables, the lattice Green
table, the measured-line table, the luminosity-schedule memo and epoch); a
user hook that writes global state of its own is not restored.
"""
function _measure_knob_state()
    return lock(_KNOB_LOCK) do
        (entries=[(e, e.type, e.expression, e.value, copy(e.dependents)) for e in values(_KNOB_TABLE)],
         orphans=Dict(path => copy(readers) for (path, readers) in _KNOB_ORPHANS), epoch=_KNOB_EPOCH[])
    end
end
function _measure_restore_knobs!(state)
    return lock(_KNOB_LOCK) do
        _KNOB_EPOCH[] == state.epoch && return false
        empty!(_KNOB_TABLE)
        for (e, T, expression, value, dependents) in state.entries
            e.type, e.expression, e.value, e.dependents = T, expression, value, copy(dependents)
            _KNOB_TABLE[e.path] = e
        end
        empty!(_KNOB_ORPHANS)
        merge!(_KNOB_ORPHANS, state.orphans)
        _KNOB_EPOCH[] += 1
        return true
    end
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
    return _measure_same_fields(reference, policy, (:launch,)) &&
           _measure_same_fields(reference.launch, policy.launch, (:segments, _MEASURE_GEOMETRY_FIELDS...)) &&
           reference.launch.segments != policy.launch.segments
end
_measure_same_fields(a, b, skip) = all(f -> f in skip || getfield(a, f) == getfield(b, f), fieldnames(typeof(a)))
# The launch-geometry fields a segment variant may change beside the segments and still be the split class's
# question (reviewer R2's lead R2-12): the fused kernel maps each particle alike whatever the geometry (D15's
# premise), so the class judges the segments and the reason names the geometry. Every other launch field must
# equal the reference's.
const _MEASURE_GEOMETRY_FIELDS = (:threads, :blocks)
function _measure_geometry_note(reference, policy)
    changed = [f for f in _MEASURE_GEOMETRY_FIELDS if getfield(reference.launch, f) != getfield(policy.launch, f)]
    isempty(changed) && return ""
    return "; it also differs from the reference in its launch geometry (" * join(changed, ", ") * ": " *
           join(("$(f) $(getfield(policy.launch, f)) against $(getfield(reference.launch, f))" for f in changed), ", ") *
           "), taken as bitwise-neutral, so the split class judges the segments alone"
end

# The split class's verdict on a segment variant (D15): `_cuda_split_judgement` (src/track/Track.jl) on the
# variant's first call against the reference's, the line keyed from the variant's copy (which has run, so its
# compiled line is read, never recompiled), the caller's beam as it was before the measurement, the global RNG
# state. At the class's point (a point line, at most `_CUDA_SPLIT_TURNS` turns from turn 0 against the one
# kernel, the point's beam and RNG): within the bound a match, beyond it excluded. Off the point the numbers are
# a diagnostic, NOT JUDGED with its size, and NOT a match (reviewer R3's lead R3-10); `best` ranks it with the
# note only while its size is within the class's bound for its precision, the bound taken as a guide
# (`_cuda_split_guide`, `judged_by = :split_class_not_judged`; the coordinator's default for the owner's
# question Q6, reviewer R3's lead R3b-3), and excludes it beyond; a particle finite on one side only is no
# rounding difference and is excluded wherever it happens. Returns `(matches, reason, judged_by)`.
function _measure_judge_split(copy_task, reference_policy, policy, beams, reference, host, comparison, turns, start)
    matches, reason, judged_by = _measure_judge_split_class(copy_task, reference_policy, beams, reference, host,
                                                            comparison, turns, start)
    return (matches, reason * _measure_geometry_note(reference_policy, policy), judged_by)
end
function _measure_judge_split_class(copy_task, reference_policy, beams, reference, host, comparison, turns, start)
    lost = sum(r -> r.nonfinite_mismatch, comparison)
    lost == 0 || return (false, "a segment variant (D15) with $(lost) value(s) finite on one side only: not a " *
                                "rounding difference of a cut launch", :split_class)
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
    judgement.judged && isempty(off) &&
        return (isempty(judgement.violations), "the CUDA split class (D15): " * judgement.note, :split_class)
    note = judgement.judged ?
        "NOT JUDGED (" * join(off, "; ") * "); the split differs from the one kernel by " *
        "$(round(judgement.worst; digits=2)) ulps of a coordinate's scale, a diagnostic" :
        (isempty(off) ? judgement.note : replace(judgement.note, "NOT JUDGED (" => "NOT JUDGED (" * join(off, "; ") * "; "; count=1))
    P = _agreement_precision(agreement)
    guide = _cuda_split_guide(judgement.worst, P)
    guide.within && return (false, "the CUDA split class (D15): " * note * "; within the class's bound of " *
        "$(guide.bound) ulps in $(P) taken as a guide, so ranked by `best` with this note (D15, Q6)", :split_class_not_judged)
    return (false, "the CUDA split class (D15): " * note * "; " * (guide.bound === nothing ?
        "no class bound in $(P) to guide it" : "beyond the class's bound of $(guide.bound) ulps in $(P), taken as a guide") *
        ": excluded by `best` (D15, Q6)", :split_class)
end

# ---------------------------------------------------------------------------
# The arguments, judged before anything is resolved, copied or run.
# ---------------------------------------------------------------------------
_measure_buffer_label(p) = p.turn_value_buffer === 0 ? "" : " turn_value_buffer=$(p.turn_value_buffer)"
_measure_label(p::CPUThreadsExecutionPolicy) = "cpu threads=$(p.threads)" * _measure_buffer_label(p)
# Every field of the launch configuration, read from its type, so a launch field added later (the
# GPU segments) names its variants apart without an edit here.
_measure_label(p::CUDAExecutionPolicy) =
    "cuda " * join(("$(f)=$(getfield(p.launch, f))" for f in fieldnames(typeof(p.launch))), " ") *
    (p.device === nothing ? "" : " device=$(p.device)") * _measure_buffer_label(p)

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

# The task kind's own policy check, run for every variant once the beams are known and before any variant
# runs (reviewer R2's lead R2-13): a `StrongStrongTask` resolves a policy through
# `_resolve_strong_strong_policy`, which refuses a `SegmentCuts` or `SubLines` variant by name; run here on a copy
# of the task holding the variant's policy and one-particle copies of the beams on the variant's storage, so the
# refusal comes in its own words, prefixed with the variant, before the first variant's first call. A
# `TrackingTask`'s remaining refusals need its compiled line and come at the variant's first call.
_measure_check_task_policy(::TrackingTask, beams, i, label, policy) = nothing
function _measure_check_task_policy(task::StrongStrongTask, beams, i, label, policy)
    B = backend_type(policy)
    one = _measure_on_device(policy) do
        map(b -> _beam_with_rep(b, _measure_rep_copy(Phase6DRep(map(a -> Array(a)[1:min(1, end)], coordinate_arrays(b.rep))...), B), B),
            beams)
    end
    try
        _resolve_strong_strong_policy(_measure_task_copy(task, policy), one...)
    catch err
        err isa ArgumentError || rethrow()
        throw(ArgumentError("measure_execution: variant $(i) ($(label)): $(err.msg)"))
    finally
        _measure_release!(one)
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
and the beams are left bitwise as they were, the process-wide knob table a line
may write through a user hook is put back as the measurement found it, and
nothing is written to disk.
Rank the result with [`best`](@ref). Never called by `execute!`.

**The beams** are the ones `execute!` would track for the same arguments: the
task's default (a source lattice's attached beam, resolved and refused exactly
as `execute!(task)` resolves it) or the beams given (`nothing` in a
strong-strong slot keeps that slot's default; a `TrackingTask` also takes a bare
`Phase6DRep`). `TrackingTask` and `StrongStrongTask` are measured; any other
task is refused by name.

**Variants** are a vector or tuple of execution policies, or of `"name" =>
policy` pairs (a `Symbol` name too); an unlabelled policy is named by its
fields, including every CUDA launch field and any nonzero or automatic
`turn_value_buffer` request. The first variant is the reference. Admitted:
`CPUThreadsExecutionPolicy` and `CUDAExecutionPolicy` (any launch
configuration). Refused by name before anything runs: an empty set, a
non-policy, a `MultiProcessExecutionPolicy` (its ranks are a launch, not a
copy), a `PlaceholderPolicy`, a CUDA variant without a functional device, a
policy `execute!` would refuse on the variant's storage or the task kind's own
policy check would refuse (a `SegmentCuts` or `SubLines` variant of a
`StrongStrongTask`), two variants of one label, `turns < 1`, `repeats < 1`, and a `match_rule` that is not a function
of one comparison row. A refusal that needs the variant's compiled line (a cut
the line cannot take) comes at that variant's first call, after the earlier
variants' first calls. A variant whose backend differs from the caller's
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
Each variant starts its generators from the caller's committed positions,
with private iterator states and delayed history. The copies of particles
continuing a slow Float32 ramp carry their accumulated rounding corrections.
A measurement cannot
reserve a fresh generator or advance the caller's position.

**The protocol**: every call -- a variant's first, its timed ones, the one
that records its receipts -- runs on a FRESH copy of the task (made by the
rules above) and fresh beam copies, built before the clock starts, and runs
`turns` turns from the caller's turn (`start_turn = task.next_turn[]`), so
every call tracks the same turns from the same state: a cache a run grows (the
PIC Green cache in a strong-strong task's runtime cache) is not carried from
one call into the next. Each variant first runs once (`first_call_seconds`,
`jit_seconds`, the result every comparison reads); then `repeats` rounds, each
running every variant once, the order rotated by one variant per round, so no
variant always runs first or last; then one more, untimed call per variant
under an audit of its own records its receipts (so no timed call carries the
audit's cost, and the caller's audit, if any, receives nothing). A CUDA call
synchronizes the device before its clock stops. The process-wide knob table is
saved before the measurement and put back after every call and at the end, on
every exit. Thus
every call starts from the caller's knobs, and the caller's next `execute!`
finds them as they were; the restore moves the knob epoch forward, so a task
compiled meanwhile recompiles. A call that fails (a launch the device rejects
at run time, a refusal of `execute!` on the copy) stops the measurement with
its own error, after an error log naming the variant.

**Time per turn** is a timed call's wall time over `turns`: a call is a whole
run of `turns` turns of a fresh task, so the task's per-run setup (the line's
`compile_runtime`, the plans, a run's caches built cold) is in it, spread over
`turns`; measure with as many turns as the planned run's setup should weigh.

**Compile time** is `first_call_seconds` minus the median timed call. Both are
like calls, so it is what THIS process generated for the variant on its first
call: Julia's compilation, device code, the process-wide tables a first call
builds (the CUDA occupancy and segment-plan tables, the lattice Green table). A
variant whose code an earlier variant (or an earlier call in the process)
already generated shows about zero, and its `jit_seconds` too; the first
variant to need the code pays for every later one. Compare cold compile costs
in a fresh process per variant.

**The comparison** (per beam and coordinate, against the first variant's first
call): `bitwise`, `max_ulps`, `fraction_differing`, `nonfinite_mismatch` (see
[`ExecutionVariantMeasurement`](@ref)); `repeat_spread` holds each variant's own
run-to-run spread by the same metric. `matches`, and the rule that decided it
(`judged_by`): a given `match_rule` (a function of one row answering `true` or
`false`, applied to every row, for example
`r -> r.max_ulps <= 4 && r.nonfinite_mismatch == 0`; a rounding class is
supplied this way) decides (`:match_rule`); else, when the reference and the
variant both repeat bitwise, only a bitwise result matches (`:bitwise`); when
either does not (a CUDA strong-strong PIC or spectral task accumulates with
float atomics), a variant matches when every coordinate is within four times
the larger of the two runs' own spreads of that coordinate, with no more
particles finite on one side only than the larger of their own counts
(`:run_spread`): a disagreement the size of the computation's own noise is not
a mismatch, and the larger of the two makes the verdict on the same two runs
the same whichever is listed first. A CUDA segment variant of a `TrackingTask`
is judged by the split class (`:split_class`, D15 of
docs/design/gpu_line_segments.md), also when it changes the launch geometry
(`threads`, `blocks`) beside the segments: the class judges the segments, the
geometry taken as bitwise-neutral (the fused kernel maps each particle alike
whatever the geometry, D15's premise; measured bitwise across 64/128/256
threads on the case-L line) and named in the reason. Off the class's point it
is NOT JUDGED, not a match, and kept in `best`'s ranking only within the
class's bound taken as a guide (`:split_class_not_judged`).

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

# One call: a fresh task copy (`_measure_task_copy`) and fresh beam copies, built before the clock starts;
# the call and the device synchronization timed; the result gathered to the host and the beam copies
# released after it stops; the knob table put back as `knobs` saved it, on every exit (R2-1). A call that
# fails aborts the measurement with the failure itself, after an error log naming the variant (the failure's
# own stack does not say which policy ran). Returns the copy too: a segment variant's judgement (D15) reads
# the line its first call compiled.
function _measure_call(task, beams::Tuple, label::String, policy, ::Type{B}, turns::Int, start::Int64,
                       knobs) where {B}
    copy_task = _measure_task_copy(task, policy)
    copies = _measure_on_device(() -> map(b -> _measure_beam_copy(b, B), beams), policy)
    timed = try
        _measure_on_device(policy) do
            _measure_ramp_history!(copy_task,task,copies,beams)
            @timed begin
                execute!(copy_task, copies...; turns=turns, start_turn=start)
                _measure_synchronize(B)
            end
        end
    catch
        @error "measure_execution: variant $(repr(label)) ($(_measure_label(policy))) failed; the measurement " *
               "stops with its error. It ran on copies of the task and beams; the knob table is put back as " *
               "the measurement found it."
        _measure_release!(copies)
        rethrow()
    finally
        _measure_restore_knobs!(knobs)
    end
    host = _measure_host(copies)
    _measure_release!(copies)
    return (seconds=timed.time, bytes=Int(timed.bytes), jit=timed.compile_time + timed.recompile_time, host=host,
            task=copy_task)
end

function _measure_quantile(sorted::Vector{Float64}, p::Float64)
    n = length(sorted)
    n == 1 && return sorted[1]
    h = (n - 1) * p + 1
    lo = floor(Int, h)
    return lo >= n ? sorted[n] : sorted[lo] + (h - lo) * (sorted[lo+1] - sorted[lo])
end

function _measure(task::AbstractTask, beams::Tuple, parsed, turns::Int, repeats::Int, match_rule)
    knobs = _measure_knob_state()
    try
        return _measure_runs(task, beams, parsed, turns, repeats, match_rule, knobs)
    finally
        _measure_restore_knobs!(knobs)
    end
end

function _measure_runs(task::AbstractTask, beams::Tuple, parsed, turns::Int, repeats::Int, match_rule, knobs)
    start = task.next_turn[]
    storage = _measure_storage(first(beams))
    load_before = Sys.loadavg()
    n = length(parsed)
    for (i, (label, policy)) in enumerate(parsed)
        _measure_check_task_policy(task, beams, i, label, policy)
    end
    # The first calls, in variant order, timed exactly as the later calls (no audit; R2-6).
    firsts = Any[]
    Base.ScopedValues.with(_ACTIVE_EXECUTION_AUDIT => nothing) do
        for (label, policy) in parsed
            push!(firsts, _measure_call(task, beams, label, policy, backend_type(policy), turns, start, knobs))
        end
    end
    reference = firsts[1].host
    calls = [Float64[] for _ in 1:n]
    bytes = [typemax(Int) for _ in 1:n]
    spread = Any[Any[] for _ in 1:n]
    # The timed rounds: every call on a fresh copy (R2-2), the order rotated by one variant per round.
    Base.ScopedValues.with(_ACTIVE_EXECUTION_AUDIT => nothing) do
        for round in 1:repeats, k in 0:(n-1)
            v = mod(round - 1 + k, n) + 1
            label, policy = parsed[v]
            call = _measure_call(task, beams, label, policy, backend_type(policy), turns, start, knobs)
            push!(calls[v], call.seconds)
            bytes[v] = min(bytes[v], call.bytes)
            spread[v] = _measure_spread_merge(spread[v], _measure_compare(firsts[v].host, call.host))
        end
    end
    # The receipts: one more call per variant, untimed, into an audit of its own, so no timed call carries the
    # audit's cost (R2-6) and the caller's audit receives nothing.
    receipts = Vector{ExecutionAuditReceipt}[]
    for (label, policy) in parsed
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            _measure_call(task, beams, label, policy, backend_type(policy), turns, start, knobs)
        end
        push!(receipts, execution_receipts(audit))
    end
    reference_spread = spread[1]
    rows = ExecutionVariantMeasurement[]
    for (v, (label, policy)) in enumerate(parsed)
        B = backend_type(policy)
        sorted = sort(calls[v])
        steady = _measure_quantile(sorted, 0.5)
        per_turn = map(s -> s / turns, (median=steady, min=sorted[1], q25=_measure_quantile(sorted, 0.25),
                                        q75=_measure_quantile(sorted, 0.75), max=sorted[end]))
        comparison = _measure_compare(reference, firsts[v].host)
        matches, reason, judged_by = v == 1 ? (true, "the reference (variant 1)", :reference) :
            _measure_split_variant(task, parsed[1][2], policy, match_rule, comparison) ?
                _measure_judge_split(firsts[v].task, parsed[1][2], policy, beams, reference, firsts[v].host, comparison,
                                     turns, start) :
                _measure_judgement(comparison, match_rule, reference_spread, spread[v])
        configuration = _measure_on_device(policy) do
            probe = _measure_rep_copy(Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [0.0]), B)
            configuration_report(policy, probe)
        end
        push!(rows, ExecutionVariantMeasurement(label, policy, B, B !== storage, configuration, receipts[v],
            firsts[v].seconds, firsts[v].seconds - steady, firsts[v].jit, calls[v], per_turn, bytes[v],
            spread[v], comparison, matches, reason, judged_by))
    end
    rep1 = _measure_rep(first(beams))
    device = any(p -> p[2] isa CUDAExecutionPolicy, parsed) ? CUDA.name(CUDA.device()) : nothing
    environment = (julia_threads=Threads.nthreads(:default), load_average_before=load_before,
                   load_average_after=Sys.loadavg(), cuda_device=device)
    return ExecutionMeasurement(nameof(typeof(task)), turns, repeats, start,
        [length(_measure_rep(b)) for b in beams], eltype(rep1.x),
        match_rule === nothing ? "bitwise, or within $(_MEASURE_SPREAD_FACTOR)x the larger of the two runs' spreads " *
                                 "when either run does not repeat bitwise" : repr(match_rule), rows, environment)
end

"""
    best(report::ExecutionMeasurement; planned_turns) -> ExecutionRanking

Rank the variants of `report` for a run of `planned_turns` turns (an integer of
at least 1): the score of a variant is its compile time (clamped at zero) plus
`planned_turns` times its median time per turn, lowest first. The compile term
is what this process generated on the variant's first call (see
[`measure_execution`](@ref)): the first variant to need code pays for every later
one, so in one report the first variant's compile is the process's, not the
variant's; compare cold compile costs in a fresh process per variant, and read
`ranked`'s `jit_seconds` beside it. The time per turn is a fresh task's whole
run over the MEASURED turns, so a task's per-run setup is spread over them and
then multiplied by the PLANNED turns: measured by reviewer R2 on the case-L
line at 8 cells (CPU, 20,000 particles, 4 threads), 53.8 ms per turn at
`turns = 1`, 47.0 at 5 and 42.8 at 25, so a score for 100,000 planned turns
from a one-turn measurement is about 25% high. Between variants whose setup is
alike (thread counts) the order holds; variants whose setup differs (another
backend, segments) can be reordered. Measure with enough turns that the setup
is small against them (separating the setup from the per-turn slope is an open
question for the owner). A variant that does not repeat bitwise
carries its own spread in its `note`; equal scores
share a rank and keep the report's order. A variant whose result does not match
the reference (`matches == false`) is excluded with its reason shown; the
reference itself always matches, so a ranking is never empty. The one exception
is a segment variant the CUDA split class leaves NOT JUDGED within the class's
bound for its precision, taken as a guide (`judged_by = :split_class_not_judged`;
D15 of docs/design/gpu_line_segments.md, `_cuda_split_guide`): not a match, yet
ranked, its reason as the entry's `note`; beyond that bound it is excluded. The result's `policy` and `label` are
the winner's.
"""
function best(report::ExecutionMeasurement; planned_turns)
    (planned_turns isa Integer && !(planned_turns isa Bool) && planned_turns >= 1) || throw(ArgumentError(
        "best: planned_turns must be an integer of at least 1; got $(repr(planned_turns))"))
    candidates = Any[]
    excluded = Any[]
    for v in report.variants
        if v.matches || v.judged_by === :split_class_not_judged
            score = max(v.compile_seconds, 0.0) + planned_turns * v.turn_seconds.median
            # a NOT JUDGED segment variant (D15; not a match) is ranked with its note (Q6), a variant that does not
            # repeat bitwise with its own spread (R2-9); every other entry's note is ""
            notes = String[]
            v.judged_by === :split_class_not_judged && push!(notes, v.match_reason)
            all(r -> r.bitwise, v.repeat_spread) || push!(notes,
                "does not repeat bitwise: its own run-to-run spread reaches " *
                "$(round(maximum(r.max_ulps for r in v.repeat_spread); sigdigits=3)) ulps")
            push!(candidates, (label=v.label, policy=v.policy, score_seconds=score,
                               compile_seconds=v.compile_seconds, turn_seconds=v.turn_seconds.median,
                               jit_seconds=v.jit_seconds, note=join(notes, "; ")))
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
                "alloc bytes | own spread ulps | matches (judged by)")
    for v in report.variants
        t = v.turn_seconds
        println(io, "  ", v.label, " | ", nameof(v.backend), v.storage_moved ? " (moved)" : "", " | ",
                _measure_ms(v.first_call_seconds), " | ", _measure_ms(v.compile_seconds), " | ",
                _measure_ms(v.jit_seconds), " | ", _measure_ms(t.median), " [", _measure_ms(t.min), ", ",
                _measure_ms(t.q25), ", ", _measure_ms(t.q75), ", ", _measure_ms(t.max), "] | ",
                v.allocated_bytes, " | ", round(maximum((r.max_ulps for r in v.repeat_spread); init=0.0); sigdigits=3),
                all(r -> r.bitwise, v.repeat_spread) ? " (bitwise)" : "", " | ", v.matches, " (", v.judged_by, ")",
                (!v.matches || v.judged_by in (:split_class, :split_class_not_judged, :run_spread)) ? " ($(v.match_reason))" : "")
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
                round(max(r.compile_seconds, 0.0); sigdigits=4), " s (jit ", round(r.jit_seconds; sigdigits=3),
                " s) + ", ranking.planned_turns, " x ",
                _measure_ms(r.turn_seconds), " ms", isempty(r.note) ? "" : " [$(r.note)]")
    end
    for e in ranking.excluded
        println(io, "  excluded: ", e.label, ": ", e.reason)
    end
    print(io, "  (compile is what this process generated on the variant's first call: the first variant to need code ",
              "pays for every later one; compare cold compile costs in a fresh process per variant)")
end
Base.show(io::IO, ranking::ExecutionRanking) =
    print(io, "ExecutionRanking($(ranking.planned_turns) turns, best $(repr(ranking.label)))")
