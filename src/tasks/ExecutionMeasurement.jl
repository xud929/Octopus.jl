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
`judged_by`, the judgement and its rule (see
[`measure_execution`](@ref)). `fit` stores the second length and its raw calls,
the unconstrained `setup_seconds` and `slope_seconds`, the range of slopes
from all pairs and whether the slope is resolved. On failure `error` holds
the diagnostic, `fit` is nothing, times are NaN, call and comparison vectors
are empty and allocation is unavailable (-1). On success `error` is nothing.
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
    fit::Union{Nothing,NamedTuple}
    error::Union{Nothing,String}
end

# Reports assembled with the original constructor have only the amortized rate.
ExecutionVariantMeasurement(args::Vararg{Any,17}) = ExecutionVariantMeasurement(args..., nothing, nothing)

"""
    ExecutionMeasurement

What [`measure_execution`](@ref) returns: `task` (the task kind's name),
`turns`, `repeats`, `start_turn` (the caller's task position every call ran
from), `particles` (per beam), `eltype` (the coordinates' type), `match_rule`
(the default rules or the caller's `repr`), `variants` (one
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
best first. Each score is nonnegative compile cost plus setup once and
`planned_turns` times the fitted rate (see [`best`](@ref)). The rows give
these terms, label, policy, rank, JIT time and any uncertainty note.
`excluded` lists the other labels and reasons. `label` and `policy` name
the winner. Equal scores share a rank and keep the report's order.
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

The judgement for an explicit rule or a comparison on the same backend
and segment choice. A given `match_rule` decides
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

# A segment change may be combined with a launch geometry change.
_measure_split_variant(task, reference, policy, rule) =
    rule === nothing && task isa TrackingTask && reference isa CUDAExecutionPolicy &&
    policy isa CUDAExecutionPolicy && reference.launch.segments != policy.launch.segments

function _measure_geometry_note(reference, policy)
    changed = [f for f in (:threads, :blocks) if getfield(reference.launch, f) != getfield(policy.launch, f)]
    isempty(changed) && return ""
    return "; it also differs from the reference in its launch geometry (" * join(changed, ", ") * ": " *
           join(("$(f) $(getfield(policy.launch, f)) against $(getfield(reference.launch, f))" for f in changed), ", ") * ")"
end

# End-of-window G on the actual task. The CPU arm anchors a mixed pair.
# For a split compare the two CUDA results, but centre envT on an unperturbed
# CPU run. A member is a whole run, including both beams of a collision.
function _measure_g(input, anchor, other, cpu_run, member_run)
    rows = Any[]
    for b in eachindex(input)
        x, a, c = map(h -> Phase6DRep(h[b]...), (input, anchor, other))
        T = eltype(x.x)
        T in _CROSS_BACKEND_POINT_PRECISIONS ||
            return (false, "NOT JUDGED: G has no calibration for $T", :not_judged)
        scale = max.(_rounding_maxabs(x), _rounding_maxabs(a))
        diff = _rounding_distance(c, a, scale, T)
        any(d -> d.lost + d.gained > 0, diff) &&
            return (false, "G: beam $b has values finite on only one arm", :generic)
        _rounding_alive(a) > 0 ||
            return (false, "NOT JUDGED: beam $b has no common finite particle", :not_judged)
        push!(rows, (;T, scale, diff))
    end
    detail = "G = $(_ROUNDING_G) x max(envT, 1) ulps of scale"
    all(r -> all(d -> d.ulps <= _ROUNDING_G, r.diff), rows) &&
        return (true, "within $detail (unit floor suffices)", :generic)
    cpu = cpu_run()
    env = zeros(length(rows), length(_COORDINATE_NAMES))
    for m in 1:_ROUNDING_MEMBERS
        moved = member_run(m)
        for (b, r) in enumerate(rows)
            d = _rounding_distance(Phase6DRep(moved[b]...), Phase6DRep(cpu[b]...), r.scale, r.T)
            for (k, c) in enumerate(d)
                if c.lost + c.gained > 0 || !isfinite(c.ulps)
                    return (false, "NOT JUDGED: beam $b, undefined CPU envelope at member $m", :not_judged)
                end
                env[b, k] = max(env[b, k], c.ulps)
            end
        end
    end
    failures = String[]
    for (b, r) in enumerate(rows), (k, c) in enumerate(_COORDINATE_NAMES)
        q = r.diff[c].ulps
        bound = _ROUNDING_G * max(env[b, k], 1.0)
        q <= bound || push!(failures, "beam $b $c: $q > $bound")
    end
    detail *= " ($(_ROUNDING_MEMBERS) CPU perturbations, envT by beam and coordinate = $env)"
    return isempty(failures) ? (true, "within $detail", :generic) :
        (false, "beyond $detail at " * join(failures, ", "), :generic)
end

function _measure_generic(task, beams, parsed, firsts, v, turns, start, knobs)
    ref, policy = parsed[1][2], parsed[v][2]
    a, b = policy isa CPUThreadsExecutionPolicy ? (v,1) : (1,v)
    cpu = parsed[a][2] isa CPUThreadsExecutionPolicy ? parsed[a][2] : CPUThreadsExecutionPolicy(threads=1)
    run_member(m) = _measure_call(task, beams, "envT", cpu, CPUThreadsBackend,
                                  turns, start, knobs; member=m).host
    cpu_centre() = parsed[a][2] isa CPUThreadsExecutionPolicy ? firsts[a].host : run_member(0)
    result = try
        Base.ScopedValues.with(_ACTIVE_EXECUTION_AUDIT => nothing) do
            _measure_g(_measure_host(beams), firsts[a].host, firsts[b].host, cpu_centre, run_member)
        end
    catch err
        err isa InterruptException && rethrow()
        (false, "NOT JUDGED: CPU envelope failed: " * sprint(showerror, err), :not_judged)
    end
    ref isa CUDAExecutionPolicy && policy isa CUDAExecutionPolicy || return result
    return (result[1], "CUDA split: " * result[2] * _measure_geometry_note(ref, policy), result[3])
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
            "measure_execution: match_rule must be nothing (default) or a function of one comparison row " *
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

**Sampling.** Run the requested window once per variant, then warm the
second length separately. Interleave variants in rotating order for
`repeats` rounds. Each round measures the requested
window and a shorter prefix (half as many turns, rounded down). For a
one-turn request the second length is two turns, so a finite program must
also cover the second turn. The order of the two lengths alternates.
One further requested-length call records receipts outside timed samples.
Copies are fresh every time. Only execution and device synchronization
are timed. The knob table and Octopus seed and method are restored after
each call. Julia's task RNG is restored on exit. As for `execute!`, arbitrary
external side effects of user callbacks cannot be rolled back.

A call failure warns once and excludes that variant with its error. If the
first variant fails, no other row can match. Input and policy validation
still precedes all runs. Errors in a caller's comparison rule propagate.

**Time per turn.** `turn_seconds` describes requested-window times divided
by `turns`, including amortized setup. `fit` separates the setup intercept
and slope from the two medians. A nonpositive lower slope or only one
repeat leaves the slope uncertain. The range spans paired extremes,
without a statistical confidence claim.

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
supplied this way) decides (`:match_rule`). Otherwise use G across CPU and
CUDA or across CUDA segment choices (`:generic`). Compare per-coordinate
differences at window end in ulps of the larger input and anchor maxima
(CPU for a mixed pair, first CUDA run for a split). Above the 32-ulp floor,
replay the same window on eight one-ulp CPU perturbations in the beam's
precision. The bound is 32 times the larger of one and the resulting
envelope. Finite mismatches fail. Unsupported precision, no common survivor
or an unavailable envelope leaves a visible `:not_judged` exclusion.
Within one backend and segment choice require bitwise equality (`:bitwise`)
or, for noisy repeats, four times the larger per-coordinate spread
(`:run_spread`), allowing at most the larger observed finiteness mismatch.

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
# the call and the device synchronization timed; the result gathered to the host, copies released,
# the knob table and counter RNG restored even on a failed copy or launch.
function _measure_call(task, beams::Tuple, label::String, policy, ::Type{B}, turns::Int, start::Int64,
                       knobs; member=0) where {B}
    seed, method = global_rng_seed(), global_rng_method()
    try
        copy_task = _measure_task_copy(task, policy)
        copies = _measure_on_device(() -> map(b -> _measure_beam_copy(b, B), beams), policy)
        try
            timed = _measure_on_device(policy) do
                _measure_ramp_history!(copy_task,task,copies,beams)
                if member != 0
                    for b in copies
                        rep = _measure_rep(b)
                        moved = _rounding_member(rep, member)
                        foreach(copyto!, coordinate_arrays(rep), coordinate_arrays(moved))
                    end
                end
                _measure_synchronize(B)
                @timed begin
                    execute!(copy_task, copies...; turns=turns, start_turn=start)
                    _measure_synchronize(B)
                end
            end
            return (seconds=timed.time, bytes=Int(timed.bytes), jit=timed.compile_time + timed.recompile_time,
                    host=_measure_host(copies), task=copy_task)
        finally
            _measure_release!(copies)
        end
    finally
        _measure_restore_knobs!(knobs)
        set_global_rng!(; seed, method)
    end
end

function _measure_quantile(sorted::Vector{Float64}, p::Float64)
    n = length(sorted)
    n == 1 && return sorted[1]
    h = (n - 1) * p + 1
    lo = floor(Int, h)
    return lo >= n ? sorted[n] : sorted[lo] + (h - lo) * (sorted[lo+1] - sorted[lo])
end

function _measure_fit(turns, calls, other_turns, other_calls)
    n, a, m, b = turns < other_turns ? (turns, calls, other_turns, other_calls) :
                                       (other_turns, other_calls, turns, calls)
    lo, hi = _measure_quantile(sort(a), 0.5), _measure_quantile(sort(b), 0.5)
    slope = (hi - lo) / (m - n)
    range = ((minimum(b) - maximum(a)) / (m - n), (maximum(b) - minimum(a)) / (m - n))
    return (; other_turns, other_calls, setup_seconds=lo - n*slope, slope_seconds=slope,
            slope_range=range, resolved=length(a) > 1 && range[1] > 0)
end

function _measure(task::AbstractTask, beams::Tuple, parsed, turns::Int, repeats::Int, match_rule)
    knobs = _measure_knob_state()
    rng, tls = copy(Random.default_rng()), copy(Random.get_tls_seed())
    seed, method = global_rng_seed(), global_rng_method()
    try
        return _measure_runs(task, beams, parsed, turns, repeats, match_rule, knobs)
    finally
        _measure_restore_knobs!(knobs)
        set_global_rng!(; seed, method)
        copy!(Random.default_rng(), rng)
        copy!(Random.get_tls_seed(), tls)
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
    other_turns = turns == 1 ? 2 : turns ÷ 2
    firsts = Vector{Any}(undef, n)
    errors = Union{Nothing,String}[nothing for _ in 1:n]
    calls = [Float64[] for _ in 1:n]
    other = [Float64[] for _ in 1:n]
    bytes = fill(typemax(Int), n)
    spread = Any[Any[] for _ in 1:n]
    receipts = [ExecutionAuditReceipt[] for _ in 1:n]
    function sample_window(v, count)
        errors[v] === nothing || return nothing
        label, policy = parsed[v]
        try
            return _measure_call(task, beams, label, policy, backend_type(policy), count, start, knobs)
        catch err
            err isa InterruptException && rethrow()
            errors[v] = sprint(showerror, err)
            @warn "measure_execution: variant $(repr(label)) ($(_measure_label(policy))) failed at $count turns, excluded: $(errors[v])"
            return nothing
        end
    end
    Base.ScopedValues.with(_ACTIVE_EXECUTION_AUDIT => nothing) do
        for v in 1:n
            firsts[v] = sample_window(v, turns)
        end
        # A different length can select different code (one turn versus
        # a loop). Keep that first use out of both steady distributions.
        for v in 1:n
            sample_window(v, other_turns)
        end
        for round in 1:repeats, k in 0:(n-1)
            v = mod(round - 1 + k, n) + 1
            for count in (isodd(round) ? (turns, other_turns) : (other_turns, turns))
                call = sample_window(v, count)
                call === nothing && break
                if count == turns
                    push!(calls[v], call.seconds)
                    bytes[v] = min(bytes[v], call.bytes)
                    spread[v] = _measure_spread_merge(spread[v], _measure_compare(firsts[v].host, call.host))
                else
                    push!(other[v], call.seconds)
                end
            end
        end
    end
    for v in 1:n
        errors[v] === nothing || continue
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            sample_window(v, turns)
        end
        receipts[v] = execution_receipts(audit)
    end
    rows = ExecutionVariantMeasurement[]
    for (v, (label, policy)) in enumerate(parsed)
        B = backend_type(policy)
        if errors[v] !== nothing
            unavailable = (median=NaN, min=NaN, q25=NaN, q75=NaN, max=NaN)
            push!(rows, ExecutionVariantMeasurement(label, policy, B, B !== storage, (), ExecutionAuditReceipt[],
                NaN, NaN, NaN, Float64[], unavailable, -1, Any[], Any[], false, errors[v], :failed, nothing, errors[v]))
            continue
        end
        sorted = sort(calls[v])
        steady = _measure_quantile(sorted, 0.5)
        per_turn = map(s -> s / turns, (median=steady, min=sorted[1], q25=_measure_quantile(sorted, 0.25),
                                        q75=_measure_quantile(sorted, 0.75), max=sorted[end]))
        fit = _measure_fit(turns, calls[v], other_turns, other[v])
        comparison = errors[1] === nothing ? _measure_compare(firsts[1].host, firsts[v].host) : Any[]
        matches, reason, judged_by = if errors[1] !== nothing
            (false, "NOT JUDGED: reference $(parsed[1][1]) failed", :no_reference)
        elseif v == 1
            (true, "the reference (variant 1)", :reference)
        elseif match_rule === nothing && (backend_type(parsed[1][2]) !== B ||
                _measure_split_variant(task, parsed[1][2], policy, match_rule))
            _measure_generic(task, beams, parsed, firsts, v, turns, start, knobs)
        else
            _measure_judgement(comparison, match_rule, spread[1], spread[v])
        end
        configuration = _measure_on_device(policy) do
            probe = _measure_rep_copy(Phase6DRep([0.0], [0.0], [0.0], [0.0], [0.0], [0.0]), B)
            configuration_report(policy, probe)
        end
        push!(rows, ExecutionVariantMeasurement(label, policy, B, B !== storage, configuration, receipts[v],
            firsts[v].seconds, firsts[v].seconds - steady, firsts[v].jit, calls[v], per_turn, bytes[v],
            spread[v], comparison, matches, reason, judged_by, fit, nothing))
    end
    rep1 = _measure_rep(first(beams))
    device = any(p -> p[2] isa CUDAExecutionPolicy, parsed) ? CUDA.name(CUDA.device()) : nothing
    environment = (julia_threads=Threads.nthreads(:default), load_average_before=load_before,
                   load_average_after=Sys.loadavg(), cuda_device=device)
    return ExecutionMeasurement(nameof(typeof(task)), turns, repeats, start,
        [length(_measure_rep(b)) for b in beams], eltype(rep1.x),
        match_rule === nothing ? "bitwise, or within $(_MEASURE_SPREAD_FACTOR)x the larger of the two runs' spreads " *
                                 "when either run does not repeat bitwise, G across backends and CUDA splits" : repr(match_rule), rows, environment)
end

"""
    best(report::ExecutionMeasurement; planned_turns) -> ExecutionRanking

Rank successful matches by compile cost (clamped at zero), plus one setup
and `planned_turns` times the estimated slope. The compile cost is what
this process generated on first use. Code can be shared across variants,
so compare cold costs in separate processes. A negative fitted setup or a
nonpositive rate falls back to zero setup and the measured amortized rate.
Unresolved fits are flagged in `note`. Ties retain report order. Failure,
missing reference, unjudged comparisons and mismatches are excluded with
reasons. With no eligible row this throws `ArgumentError`.
"""
function best(report::ExecutionMeasurement; planned_turns)
    (planned_turns isa Integer && !(planned_turns isa Bool) && planned_turns >= 1) || throw(ArgumentError(
        "best: planned_turns must be an integer of at least 1; got $(repr(planned_turns))"))
    candidates = Any[]
    excluded = Any[]
    for v in report.variants
        if v.matches && v.error === nothing
            notes = String[]
            setup, rate = 0.0, v.turn_seconds.median
            if v.fit !== nothing
                f = v.fit
                if f.setup_seconds >= 0 && f.slope_seconds > 0
                    setup, rate = f.setup_seconds, f.slope_seconds
                else
                    push!(notes, "nonphysical fit, using measured amortized rate")
                end
                f.resolved || push!(notes, "uncertain slope, range $(f.slope_range) s/turn")
            end
            score = max(v.compile_seconds, 0.0) + setup + planned_turns * rate
            all(r -> r.bitwise, v.repeat_spread) || push!(notes,
                "does not repeat bitwise: its own run-to-run spread reaches " *
                "$(round(maximum(r.max_ulps for r in v.repeat_spread); sigdigits=3)) ulps")
            push!(candidates, (label=v.label, policy=v.policy, score_seconds=score,
                               compile_seconds=v.compile_seconds, setup_seconds=setup, turn_seconds=rate,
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
                "setup ms | slope ms [range] | alloc bytes | own spread ulps | matches (judged by)")
    for v in report.variants
        if v.error !== nothing
            println(io, "  ", v.label, " | ", nameof(v.backend), " | failed: ", v.error)
            continue
        end
        t = v.turn_seconds
        f = v.fit
        fit = f === nothing ? "unavailable | unavailable" :
            "$(_measure_ms(f.setup_seconds)) | $(_measure_ms(f.slope_seconds)) [$(join(_measure_ms.(f.slope_range), ", "))]" *
            (f.resolved ? "" : " uncertain")
        println(io, "  ", v.label, " | ", nameof(v.backend), v.storage_moved ? " (moved)" : "", " | ",
                _measure_ms(v.first_call_seconds), " | ", _measure_ms(v.compile_seconds), " | ",
                _measure_ms(v.jit_seconds), " | ", _measure_ms(t.median), " [", _measure_ms(t.min), ", ",
                _measure_ms(t.q25), ", ", _measure_ms(t.q75), ", ", _measure_ms(t.max), "] | ", fit, " | ",
                v.allocated_bytes, " | ", round(maximum((r.max_ulps for r in v.repeat_spread); init=0.0); sigdigits=3),
                all(r -> r.bitwise, v.repeat_spread) ? " (bitwise)" : "", " | ", v.matches, " (", v.judged_by, ")",
                (!v.matches || v.judged_by in (:generic, :run_spread)) ? " ($(v.match_reason))" : "")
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
                " s) + setup ", _measure_ms(r.setup_seconds), " ms + ", ranking.planned_turns, " x ",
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
