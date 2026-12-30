# The rounding reader: one judgement of an instance's rounding, CPU against CUDA (G), each
# arm against its 256-bit reference (X), the coordinates the exact map leaves untouched, and
# the declared classes (docs/design/rounding_simplification.md, sections 1, 2, 4.1 and 5; the
# rounding policy, docs/design/rounding_policy.md, as adopted 2026-12-08 with the owner's
# answers of 2026-12-11). It replaced the per-kind classes of plan steps 6 to 9d, removed by the
# batch's unit U1b with the machinery that judged them (the note's section 4.3).
#
# Why here, in src/contracts/, included after the tasks: the reader is a contract-layer
# judgement (the element contract's G is its subset, and the contract, the suite's two
# rounding files and the scripts call this one entry), it reads `_cross_backend_track!`,
# `_contract_default_initial_rep` and the 256-bit routes in Contracts.jl, and it drives
# `TrackingTask` and names `DeclaredClass` in its signatures, so it follows the tasks as
# the other late contract files do (analysis_effectiveness.jl, the Twiss contracts) rather
# than sitting with the generic tracking infrastructure; its one tracking hook, the
# element-boundary scale, lives in the CPU route (src/track/phase6d_track.jl) with its
# recorder, `DeclaredClass` and the reader's constants in src/track/Track.jl.

# ---------------------------------------------------------------------------
# The metric
# ---------------------------------------------------------------------------

"""
    _rounding_distance(arm, ref, scale, T) -> NamedTuple{_COORDINATE_NAMES}

Per coordinate the largest `|arm - ref|` over the particles finite on both, formed in
BigFloat when either side is one (a 256-bit reference is not rounded to the arm's type
before the difference), in ulps of `scale[c]` in `T`, the precision passed explicitly
(`eps(T(scale))`: `_cross_backend_agreement` promotes to the wider type, which would count a
BigFloat reference's ulps); each entry `(ulps, max_abs, lost, gained)`, `lost` the particles
finite in `ref` and not in `arm`, `gained` the reverse. A zero scale reads 0 when the
difference is 0 and `Inf` otherwise. The triage's `distance`
(validation/rounding_triage.jl), moved with the scale passed in
(docs/design/rounding_simplification.md, section 1, "The metric").
"""
function _rounding_distance(arm, ref, scale, ::Type{T}) where {T<:AbstractFloat}
    rows = Any[]
    for (k, name) in enumerate(_COORDINATE_NAMES)
        a = coordinate_arrays(arm)[k]
        r = coordinate_arrays(ref)[k]
        length(a) == length(r) || throw(ArgumentError(
            "_rounding_distance: $(name) has $(length(a)) particles on one side and $(length(r)) on the other"))
        dmax = 0.0
        lost = 0
        gained = 0
        for i in eachindex(a)
            fa, fr = isfinite(a[i]), isfinite(r[i])
            if !(fa && fr)
                fr && !fa && (lost += 1)
                fa && !fr && (gained += 1)
                continue
            end
            d = (a[i] isa BigFloat || r[i] isa BigFloat) ? Float64(abs(big(a[i]) - big(r[i]))) :
                abs(Float64(a[i]) - Float64(r[i]))
            dmax = max(dmax, d)
        end
        s = Float64(scale[k])
        ulps = s == 0 ? (dmax == 0 ? 0.0 : Inf) : dmax / Float64(eps(T(s)))
        push!(rows, name => (ulps=ulps, max_abs=dmax, lost=lost, gained=gained))
    end
    return (; rows...)
end

"""
    _rounding_member(rep, m) -> Phase6DRep

Member `m` of an envelope (`_ROUNDING_MEMBERS` of them): each coordinate of each particle
moved to its next or previous float in its own type, the sign drawn from a fixed seed per
member. The one function every envelope uses (the triage's `perturbed` until the rounding
simplification batch moved it here; validation/rounding_triage.jl reads it): envT tracks the
members on the CPU in T, envX in 256 bits.
"""
function _rounding_member(rep, m::Integer)
    rng = Random.Xoshiro(0x0074726961676500 + UInt64(m))
    return Phase6DRep((map(v -> rand(rng, Bool) ? nextfloat(v) : prevfloat(v), Array(a)) for a in coordinate_arrays(rep))...)
end

_rounding_host(rep) = Phase6DRep((copy(Array(a)) for a in coordinate_arrays(rep))...)
_rounding_widen(rep, ::Type{W}) where {W} = Phase6DRep((W.(Array(a)) for a in coordinate_arrays(rep))...)
_rounding_prefix(rep, n) = Phase6DRep((Array(a)[1:n] for a in coordinate_arrays(rep))...)
_rounding_maxabs(rep) = ntuple(k -> maximum((abs(Float64(v)) for v in coordinate_arrays(rep)[k] if isfinite(v)); init=0.0), 6)
_rounding_alive(rep) = count(i -> all(k -> isfinite(coordinate_arrays(rep)[k][i]), 1:6), eachindex(coordinate_arrays(rep)[1]))
# the particles a rep keeps (every coordinate finite), by index
_rounding_kept(rep) = [i for i in eachindex(coordinate_arrays(rep)[1]) if all(k -> isfinite(coordinate_arrays(rep)[k][i]), 1:6)]
_rounding_task_managed(el) = el isa ElementSpec && _requires_tracking_task(typeof(el))

"""
    _rounding_spec_count(element) -> Int

The element specs an instance holds per turn, P's factor (`_rounding_C_A`): a spec or a
runtime op 1 (a sliced element once), a tuple the sum of its members', a `:line` spec its
members' (docs/design/rounding_simplification.md, section 5).
"""
function _rounding_spec_count(el)
    el isa Tuple && return sum(_rounding_spec_count, el; init=0)
    if el isa ElementSpec{:line}
        entries = get(getfield(el, :params), :entries, LineEntry[])
        return isempty(entries) ? 1 : sum(e -> _rounding_spec_count(getfield(e, :spec)), entries)
    end
    return 1
end

"""
    _rounding_compiled_ops(element) -> Vector{Any}

The ops an instance's compiled line runs, one per element spec at the top (a line's members
expanded, a wrapper kept whole): the element-boundary plan of its physics line
(`_element_boundary_plan`), a runtime op itself.
"""
_rounding_compiled_ops(el) = el isa AbstractTrackOp ? Any[el] :
    _element_boundary_plan(_physics_line(_runtime_entries(TrackingTask(el isa Tuple ? el : (el,)))))

# The ops a declared member may sit in: the top-level ops and, inside a wrapper of a line, its members; each op's
# declaration at the `turns` the caller judges (a survival gate reads them, `_declared_class(op, turns)`; RV2-10).
# Omit the precision to inventory all causes in the declaration coverage test.
function _rounding_declared_members(ops, T=nothing; turns::Integer=_DECLARED_SURVIVAL_TURNS)
    found = Tuple{Any,DeclaredClass}[]
    for op in ops
        _rounding_declared_walk!(found, op, T, turns)
    end
    return found
end
# A design roll and a turn wrapper forward their subject's declaration.
# Descend through the forwarding layers to find the girder, without
# counting the forwarded declaration a second time.
function _rounding_frame(op)
    while op isa Union{RefTilted,TurnModulated}
        op = op isa TurnModulated ? _turn_numeric(op.base) : op.inner
    end
    return op
end
function _rounding_declared_walk!(found, op, T, turns::Integer)
    d = _declared_class(op, turns)
    selected = T === nothing ? d : _declared_for(d, T)
    selected !== nothing && push!(found, (op, selected))
    frame = _rounding_frame(op)
    inner = frame isa MisalignedElement ? _rounding_frame(frame.inner) : frame
    if inner isa CompositeLine
        # An outer declaration already passed the placement gate. Otherwise
        # check it before descending: a dying assembly cannot borrow a member's
        # declaration. Surviving assemblies still need every member's own gate.
        if d === nothing && _survival_magnet(op) !== nothing && !_lattice_survives_declared(op, turns)
            return found
        end
        for m in _element_boundary_plan(inner)
            _rounding_declared_walk!(found, m, T, turns)
        end
    end
    return found
end

"""
    _rounding_declared_of(ops, T, nspecs=length(ops); turns=_DECLARED_SURVIVAL_TURNS) -> NamedTuple{(:declared, :members)}

THE member rule (the note's section 1, items 3 and 5), read by G (`_rounding_g`) and X
(`_rounding_read`) alike: the ops' declarations in `T` at the `turns` judged
(`_rounding_declared_members`; a lattice magnet's declaration is gated on its survival over
them, review lead RV2-10). A single op with the only declaration is a declared
instance if it represents one spec or the misalignment of an entire composite line.
Its bounds replace G and X only on the named coordinates. The line keeps its full
spec count for the generic bound. Otherwise every declared op found is a member of
a line (`members`): X not judged, G NOT JUDGED where a member bounds CPU against CUDA in `T`.
"""
function _rounding_declared_of(ops, ::Type{T}, nspecs::Integer=length(ops); turns::Integer=_DECLARED_SURVIVAL_TURNS) where {T}
    found = _rounding_declared_members(ops, T; turns=turns)
    single = length(ops) == 1 && length(found) == 1 && found[1][1] === ops[1] &&
             (nspecs == 1 || _rounding_frame(ops[1]) isa MisalignedElement{<:CompositeLine})
    return single ? (declared=found[1][2], members=Tuple{Any,DeclaredClass}[]) : (declared=nothing, members=found)
end

# The words every reader names a declaration and a line's members by (one text for G and X).
_rounding_rows_words(d::DeclaredClass) = join(("\"$(r)\"" for r in d.todo_rows), ", ")
_rounding_member_words(members) =
    join(("$(nameof(typeof(op))) in \"$(d.regime)\" (docs/todo.md: $(_rounding_rows_words(d)))" for (op, d) in members), "; ")
_rounding_line_member_reason(members, ::Type{T}) where {T} =
    "CPU against CUDA: the line holds a member whose declared class bounds CPU against CUDA in $(T): " *
    _rounding_member_words(members)
_rounding_above_turns_reason(d::DeclaredClass) =
    "above its declared class's $(d.turns) turns (\"$(d.regime)\", docs/todo.md: $(_rounding_rows_words(d)))"

# ---------------------------------------------------------------------------
# The runs
# ---------------------------------------------------------------------------

"""
    _rounding_series(element, policy, rep, turns; rng, losses=nothing) -> Dict{Int,Phase6DRep}

The reader's protocol (the triage's T4 series): one turn at a time on one task (`track!`
for a runtime op), a host snapshot after each turn 1..`turns`; a task-managed kind (a
phase-space reset) by the class protocol's single run (`_cross_backend_track!`, mutate and
restore), its snapshot at `turns` only. The global RNG at `rng` before the run. `losses`, a
Dict when given, receives at each snapshot's turn the particles gone (`dead`, every
coordinate not finite) and those an aperture stopped (`stopped`, the task's loss record:
`loss_report = false` skips only the task's reconciliation and report, not the record), so a
reader tells a loss to an aperture from any other (the review lead RV-9); a runtime op
through `track!` and a task-managed kind have no record (`stopped` 0).
"""
function _rounding_series(el, policy, rep, turns::Integer; rng=_cross_backend_point_rng(), losses=nothing)
    r = policy isa CUDAExecutionPolicy ? _contract_rep_for_backend(rep, CUDABackend) : _rounding_host(rep)
    set_global_rng!(seed=rng.seed, method=rng.method)
    snaps = Dict{Int,Any}()
    gone(snap) = length(coordinate_arrays(snap)[1]) - _rounding_alive(snap)
    if _rounding_task_managed(el)
        _cross_backend_track!(r, el, policy, turns)
        snaps[turns] = _rounding_host(r)
        losses === nothing || (losses[turns] = (dead=gone(snaps[turns]), stopped=0))
        return snaps
    end
    task = el isa AbstractTrackOp ? nothing : _comparison_task(el isa Tuple ? el : (el,); policy=policy, loss_report=false)
    for t in 1:turns
        task === nothing ? track!(r, (el,), 1; policy=policy) : execute!(task, r; turns=1)
        snaps[t] = _rounding_host(r)
        if losses !== nothing
            record = task === nothing ? nothing : loss_record(task)
            losses[t] = (dead=gone(snaps[t]), stopped=record === nothing ? 0 : Int(sum(loss_counts(record); init=0)))
        end
    end
    return snaps
end

"""
    _rounding_reference_series(big_el, base, turns; rng) -> NamedTuple

The 256-bit reference's own run (`_rounding_series` in BigFloat on the CPU) with the
element-boundary scale recorded inside it (`_ELEMENT_BOUNDARY_SCALE`): `snaps[t]` and
`scale[t]`, the largest |c| at the input and at every element exit up to turn t over the
particles the reference keeps at turn t (each particle's peak recorded op by op, folded over
the survivors after the turn: a particle a later element loses does not set its survivors'
scale, the review lead RV-5); `plan_ok` whether every `:cpu_tracking_plan` receipt of the run
says `:elementwise` (the scalar plan has no element exit) and the recorder saw `ops x turns`
exits; `plan` the receipts' strategies. A task-managed kind (mutate and restore) takes, over
the particles it keeps, the larger of each one's input and output, unhooked. Call inside
`_with_exact_reference(T)` at 256 bits.
"""
function _rounding_reference_series(big_el, base, turns::Integer; rng=_cross_backend_point_rng())
    cpu = _contract_policy(CPUThreadsBackend)
    rep = _rounding_widen(base, BigFloat)
    rec = _ElementBoundaryScale(rep)
    if _rounding_task_managed(big_el)
        managed = _rounding_series(big_el, cpu, rep, turns; rng=rng)
        out = coordinate_arrays(managed[turns])
        for k in 1:6, i in eachindex(out[k])
            v = abs(Float64(out[k][i]))
            (isfinite(v) && v > rec.peak[k, i]) && (rec.peak[k, i] = v)
        end
        return (snaps=managed, scale=Dict(turns => _element_boundary_scale(rec, _rounding_kept(managed[turns]))),
                plan_ok=true, plan=Symbol[:class_protocol], exits=0)
    end
    audit = ExecutionAudit()
    snaps = Dict{Int,Any}()
    scales = Dict{Int,Vector{Float64}}()
    r = _rounding_host(rep)
    set_global_rng!(seed=rng.seed, method=rng.method)
    nops = length(_rounding_compiled_ops(big_el))
    Base.ScopedValues.with(_ELEMENT_BOUNDARY_SCALE => rec) do
        with_execution_audit(audit) do
            step! = if big_el isa AbstractTrackOp
                () -> track!(r, (big_el,), 1; policy=cpu)
            else
                task = _comparison_task(big_el isa Tuple ? big_el : (big_el,); policy=cpu, loss_report=false)
                () -> execute!(task, r; turns=1)
            end
            for t in 1:turns
                step!()
                snaps[t] = _rounding_host(r)
                scales[t] = _element_boundary_scale(rec, _rounding_kept(snaps[t]))
            end
        end
    end
    plan = Symbol[rc.values.strategy for rc in execution_receipts(audit) if rc.consumer === :cpu_tracking_plan]
    ok = !isempty(plan) && all(==(:elementwise), plan) && rec.exits == nops * turns
    return (snaps=snaps, scale=scales, plan_ok=ok, plan=plan, exits=rec.exits, ops=nops)
end

# Every float leaf type of a compiled line, with one path per type (the reference's first check).
function _rounding_float_leaves!(acc::Dict{DataType,String}, x, path::String, depth::Int=0)
    depth > 14 && return acc
    if x isa AbstractFloat
        haskey(acc, typeof(x)) || (acc[typeof(x)] = path)
    elseif x isa AbstractArray{<:AbstractFloat}
        haskey(acc, eltype(x)) || (acc[eltype(x)] = path)
    elseif x isa Union{Tuple,NamedTuple,AbstractArray}
        for (i, v) in pairs(x)
            _rounding_float_leaves!(acc, v, path * "[$(i)]", depth + 1)
        end
    elseif isstructtype(typeof(x)) && !(x isa Union{Module,Function,DataType,Symbol,AbstractString,Task,IO})
        for f in fieldnames(typeof(x))
            isdefined(x, f) && _rounding_float_leaves!(acc, getfield(x, f), path * "." * string(f), depth + 1)
        end
    end
    return acc
end

"""
    _NUDGE_STEPS, _NUDGE_FLOOR, _NUDGE_TOLERANCE, _NUDGE_PARTICLES

The per-coordinate nudge of the 256-bit reference's verification (`_exact_reference_check`;
the simplification batch's review lead RV-2, unit F1 of its third session): each input
coordinate alone moved by the relative step `2^_NUDGE_STEPS[1]` and, both ways, by
`2^_NUDGE_STEPS[2]` on `_NUDGE_PARTICLES` particles the reference keeps, and every output
coordinate's response to the large step (the central difference, half the two runs' gap) required
to be `2^(_NUDGE_STEPS[2] - _NUDGE_STEPS[1])` times its response to the small one within
`|log2(ratio) - 140| <= _NUDGE_TOLERANCE`, wherever the small step's expected response stands at
least `2^_NUDGE_FLOOR` above `2^-precision` of the output coordinate's scale (below that the
256-bit rounding of the output hides it). A data path computed in 256 bits is linear at both
steps, the central difference to the large step's second order; a term narrowed to Float64
answers the large step and not the small one, so the response it carries is missing from the
small one. The numbers were measured on every
instance of the set in both precisions and on narrowed references
(`docs/history/simplification_batch_s3_2026_12_12_evidence/F1/`): see the evidence's
report for the distribution and the margin.
"""
const _NUDGE_STEPS = (-180, -40)
const _NUDGE_FLOOR = 32
const _NUDGE_TOLERANCE = 2.0^-20
const _NUDGE_PARTICLES = 16

"""
    _exact_reference_check(big_el, base, turns, rebuild; sample=nothing) -> NamedTuple

The three checks that a 256-bit reference ran in 256 bits (the triage's `verify_reference!`
until the rounding simplification batch moved it here; the note's section 1, item 3), each
with its numbers: every float leaf of the compiled line a BigFloat (`leaves`, the narrow ones
with a path each); the per-coordinate nudge (`nudge`, `_NUDGE_STEPS`: each input coordinate
alone at a small step and both ways at a large one, every output's response scaling with the
step; `pairs` the responses
compared, `judged` those above the floor, `worst` the largest `|log2(ratio) - 140|` with
`at` its input and output coordinate, `silent` the judged pairs answering the large step and
not the small one or with the other sign); a 512-bit run (`rebuild()` called at 512 bits, the
reference rebuilt from the T instance) agreeing with the 256-bit one to below 2^-100 of each
coordinate's scale (`gap`). `sample` the particles of `base` the nudge and the 512-bit run
take (the reader's: `_NUDGE_PARTICLES` the reference keeps at its last turn, spread over the
beam), the first `_NUDGE_PARTICLES` by default. `problem` is `nothing` when all pass, else the
failures in words. An empty sample leaves the nudge and 512-bit comparison unrun.
A nonempty sample requires a response above the floor and matching survivor indices
between the two precisions. `sentence` reports the measurements for a log. Call inside `_with_exact_reference(T)` at 256 bits. A failure is red by name in
every reader, never a skipped check.

Until RV-2 the nudge moved every input coordinate together by 2^-180 and required the output
to move by less than 2^-100: a narrowed term's zero response hid under the identity part's
(`docs/experiences.md`, "A verification that nudges every input at once cannot see a
narrowed term").
"""
function _exact_reference_check(big_el, base, turns::Integer, rebuild; sample=nothing)
    cpu = _contract_policy(CPUThreadsBackend)
    problems = String[]
    leaves = try
        _rounding_float_leaves!(Dict{DataType,String}(), big_el isa AbstractTrackOp ? big_el :
            _physics_line(_runtime_entries(TrackingTask(big_el isa Tuple ? big_el : (big_el,)))), "line")
    catch err
        push!(problems, "the leaf walk failed: " * first(sprint(showerror, err), 200))
        Dict{DataType,String}()
    end
    narrow = sort!([string(t, " at ", p) for (t, p) in leaves if t !== BigFloat])
    isempty(narrow) || push!(problems, "float leaves not BigFloat: " * join(narrow, "; "))
    ntotal = length(coordinate_arrays(base)[1])
    idx = sample === nothing ? collect(1:min(_NUDGE_PARTICLES, ntotal)) : collect(Int, sample)
    b = _rounding_widen(Phase6DRep((Array(a)[idx] for a in coordinate_arrays(base))...), BigFloat)
    rng = _cross_backend_point_rng()
    tracked(el, rep) = (r = _rounding_host(rep); set_global_rng!(seed=rng.seed, method=rng.method);
                        _cross_backend_track!(r, el, cpu, turns); r)
    small, large = _NUDGE_STEPS
    expected = large - small
    pairs = 0; judged = 0; worst = 0.0; silent = 0; at = "none"
    gap = NaN
    comparison = "empty sample at turn $(turns): nudge and 512-bit comparison NOT RUN"
    if isempty(idx)
        push!(problems, comparison)
    else
        r0 = tracked(big_el, b)
        a_in, a_out = coordinate_arrays(b), coordinate_arrays(r0)
        S = [max(maximum(v -> isfinite(v) ? abs(Float64(v)) : 0.0, a_in[j]; init=0.0),
                 maximum(v -> isfinite(v) ? abs(Float64(v)) : 0.0, a_out[j]; init=0.0)) for j in 1:6]
        bits = precision(BigFloat)
        for k in 1:6
            # the small step one way, the large step both ways: the large step's response is the central difference, so
            # the map's curvature enters it at the step's second order, not its first (a phase-sensitive map, a thin crab
            # cavity at 50 THz, read 1.0e-6 one-sided against the tolerance 2^-20, exactly 2^140 both ways; unit F1's census2)
            runs = map(((small, 1), (large, 1), (large, -1))) do (e, sgn)
                arrays = [copy(a) for a in a_in]
                arrays[k] = map(v -> v * (1 + sgn * big(2.0)^e), arrays[k])
                coordinate_arrays(tracked(big_el, Phase6DRep(arrays...)))
            end
            for j in 1:6
                S[j] == 0 && continue
                for i in eachindex(a_out[j])
                    v0, vs, vp, vm = a_out[j][i], runs[1][j][i], runs[2][j][i], runs[3][j][i]
                    (isfinite(v0) && isfinite(vs) && isfinite(vp) && isfinite(vm)) || continue
                    db = (vp - vm) / 2
                    iszero(db) && continue
                    pairs += 1
                    # the small step's expected response, in bits above 2^-bits of the output's scale
                    Float64(log2(abs(db) / S[j])) - expected + bits >= _NUDGE_FLOOR || continue
                    judged += 1
                    da = vs - v0
                    dev = (iszero(da) || sign(da) != sign(db)) ? Inf : abs(Float64(log2(db / da)) - expected)
                    isinf(dev) && (silent += 1)
                    dev > worst && (worst = dev; at = "input $(_COORDINATE_NAMES[k]), output $(_COORDINATE_NAMES[j])")
                end
            end
        end
        judged == 0 && push!(problems, "the per-coordinate nudge found no response above the 256-bit floor on " *
                                       "$(length(idx)) particles: nothing verified")
        worst <= _NUDGE_TOLERANCE || push!(problems,
            "a narrowed data path: an output's response to one input coordinate does not scale with the nudge (" *
            "the steps 2^$(small) and +-2^$(large) on $(length(idx)) particles: $(at), |log2(ratio) - $(expected)| = " *
            "$(_rounding_fmt(worst)) > $(_rounding_fmt(_NUDGE_TOLERANCE)); $(silent) of $(judged) judged responses " *
            "answer the large step and not the small one)")
        r512 = setprecision(BigFloat, 512) do
            tracked(rebuild(), _rounding_widen(b, BigFloat))
        end
        kept, kept512 = _rounding_kept(r0), _rounding_kept(r512)
        if isempty(kept) || kept != kept512
            comparison = "no common verified sample: 256-bit survivors $(kept), 512-bit survivors $(kept512)"
            push!(problems, comparison)
        else
            gap = 0.0
            for (j, (x, y)) in enumerate(zip(a_out, coordinate_arrays(r512)))
                S[j] == 0 && continue
                for i in kept
                    gap = max(gap, Float64(abs(y[i] - x[i])) / S[j])
                end
            end
            comparison = "the 512-bit run differs by $(_rounding_fmt(gap)) of scale"
            gap < 2.0^-100 || push!(problems, comparison)
        end
    end
    nudge = (particles=length(idx), pairs=pairs, judged=judged, worst=worst, at=at, silent=silent)
    sentence = isempty(idx) ? join(problems, "; ") :
               "the 256-bit reference: float leaves " * (isempty(narrow) ? "BigFloat" : "NOT all BigFloat") *
               "; each input coordinate nudged alone by 2^$(small) and by +-2^$(large) on $(length(idx)) particles: " *
               "$(judged) of $(pairs) responses above the floor, |log2(ratio) - $(expected)| at most " *
               "$(_rounding_fmt(worst)) (tolerance $(_rounding_fmt(_NUDGE_TOLERANCE)); $(at)), $(silent) silent; " *
               comparison
    return (problem=isempty(problems) ? nothing : join(problems, "; "), leaves=narrow, nudge=nudge, gap=gap,
            sentence=sentence)
end

"""
    _verify_exact_reference(big_el, base, turns, rebuild; sample=nothing) -> Union{Nothing,String}

`_exact_reference_check`'s verdict alone: `nothing` when the reference verified, else its
failures in words (the fingerprint harness's form).
"""
_verify_exact_reference(big_el, base, turns::Integer, rebuild; sample=nothing) =
    _exact_reference_check(big_el, base, turns, rebuild; sample=sample).problem

# The reader's sample for the reference's checks: `_NUDGE_PARTICLES` of the particles the 256-bit run keeps at its
# last turn, spread over the beam (the first and the last kept among them), so the nudge reaches the beam's extent
# and never a particle the reference lost (a lost particle answers nothing; docs/experiences.md, "A probe of 16
# particles loses none").
function _rounding_check_sample(last)
    kept = _rounding_kept(last)
    isempty(kept) && return Int[]
    return unique(kept[round.(Int, range(1, length(kept); length=min(_NUDGE_PARTICLES, length(kept))))])
end

# ---------------------------------------------------------------------------
# The reader
# ---------------------------------------------------------------------------

# The 256-bit reference of an instance: built, run with its element-boundary scale and verified inside
# `_with_exact_reference(T)` at 256 bits (every 256-bit run of the reader goes through that entry: MPFR's
# constant caches, `_with_exact_reference`). `problem` the red sentence when the build fails with no
# declared reason, the verification fails, or the scale was not recorded op by op.
function _rounding_exact_run(element, ::Type{T}, base, turns, runtime_label, rng, exact_build=nothing) where {T}
    return _with_exact_reference(T) do
        setprecision(BigFloat, 256) do
            _rounding_exact_inner(element, T, base, turns, runtime_label, rng, exact_build)
        end
    end
end
function _rounding_exact_inner(element, ::Type{T}, base, turns, runtime_label, rng, exact_build) where {T}
    rebuild = exact_build !== nothing ? exact_build : () -> _cross_backend_exact_reference(element, T; label=runtime_label)
    built = try
        (ok=true, el=rebuild())
    catch err
        (ok=false, el="the 256-bit reference failed to build with no declared reason (`_no_exact_route`): " *
                      first(sprint(showerror, err), 300))
    end
    built.ok || return (big_el=nothing, ref=nothing, verified=false, problem=built.el, check="not built")
    ref = _rounding_reference_series(built.el, base, turns; rng=rng)
    check = _exact_reference_check(built.el, base, turns, rebuild; sample=_rounding_check_sample(ref.snaps[turns]))
    # An empty final sample prevents verification, even if earlier turns had survivors.
    check.nudge.particles == 0 && return (big_el=built.el, ref=ref, verified=false,
        problem="the 256-bit reference has no survivors at turn $(turns): $(check.problem)", check=check.sentence)
    check.problem === nothing || return (big_el=built.el, ref=ref, verified=false,
                                         problem="the 256-bit reference failed its verification: $(check.problem)",
                                         check=check.sentence)
    ref.plan_ok || return (big_el=built.el, ref=ref, verified=false,
        problem="the element-boundary scale was not recorded op by op (the run's :cpu_tracking_plan receipts " *
                "$(ref.plan), $(ref.exits) element exits for $(get(ref, :ops, 0)) ops x $(turns) turns)",
        check=check.sentence)
    return (big_el=built.el, ref=ref, verified=true, problem=nothing, check=check.sentence)
end

# The reader's numbers in words: 2 significant digits below 0.01, 3 above. Printed through the correctly rounded decimal
# (`Base.Ryu.writeexp`, Printf's own digit generator, then the shortest form of that decimal's nearest Float64), not
# `string(round(v; sigdigits))`, whose scaled rounding can land one ulp off the decimal and print every digit of it
# ("1.2999999999999999e-73" for 1.3e-73, the third session's small observation (7); unit S of the fourth session).
_rounding_fmt(v) = v isa Integer ? string(v) : isnan(v) ? "nan" : isinf(v) ? "inf" : v == 0 ? "0" :
    _rounding_sig(v, abs(v) < 0.01 ? 2 : 3)
_rounding_sig(v, digits::Integer) = string(parse(Float64, Base.Ryu.writeexp(Float64(v), digits - 1)))

"""
    _rounding_read(label, element, T; turns, arms=:both, n=_CROSS_BACKEND_SUITE_PARTICLES,
                   cuda=nothing, runtime_label=nothing, witness=false) -> NamedTuple

THE rounding reader (docs/design/rounding_simplification.md, section 1): one instance
(`element`, built in `T`, Float64 or Float32: a spec, a tuple of specs, a `:line` spec or a
runtime op; `runtime_label` the runtime row's label for its 256-bit build), the first `n`
particles of `_contract_default_initial_rep(n, T)` at `_cross_backend_point_rng()`, tracked
turn by turn with a snapshot at every turn 1..`turns` (the 1-turn judgement the first
snapshot of the same run, not a second run). Judged at every snapshot:

1. determinism: the CPU arm twice, bitwise;
2. G (when the CUDA arm runs: `arms === :both` and a `cuda` policy): `_rounding_g`, the one
   implementation, at each judged turn, given this reader's scale and its member series: per
   coordinate CPU against CUDA over the particles finite on both within
   `_ROUNDING_G x max(envT, 1)` ulps of the scale, envT run only where the difference exceeds
   `_ROUNDING_G` (lazy); a particle lost on one backend only is a violation;
3. X, wherever a 256-bit route exists (`_cross_backend_exact_reference`, run and verified
   inside `_with_exact_reference(T)` at 256 bits, `_verify_exact_reference`, red by name on
   a failure): each arm within `C_A(P) x max(envX, 1)`, P = `_rounding_spec_count` x the
   turn, envX run only beyond `C_A(P)` (lazy); envX above `_ROUNDING_X_C` is category C,
   named and not judged in ulps; a particle the reference keeps and an arm loses (or the
   reverse) is a violation;
4. the untouched check where X runs: a coordinate the reference returns bitwise equal to its
   widened input on every particle it keeps must come back bitwise from each arm;
5. a declared instance and a line's declared members (`_rounding_declared_of`, the one
   member rule, G's and X's, at the read's `turns`, a lattice magnet's declaration gated on its
   survival over them): a declared instance's two bounds on the coordinates it bounds at
   every turn up to its `turns` (G, X and the untouched check on the rest; an exact bound that
   scales, `DeclaredClass`'s `exact_scaled`, read as the bound x max(envX, 1), envX run where a
   reading exceeds the bound itself, a coordinate above `_ROUNDING_X_C` category C); above them X and
   the untouched check NOT JUDGED, named, and G NOT JUDGED where the declaration bounds CPU
   against CUDA in `T`; a line holding a declared member: X and the untouched check not
   judged, named with the member's regime and rows, G NOT JUDGED where the member bounds CPU
   against CUDA in `T`.

Named and never passed: no route (with its declared reason), a C coordinate, a turn with no
survivor, a turn count the class protocol refuses (a task-managed kind at 1 turn) and every
other turn a task-managed kind is not read at (its last only), a declared member, a declared
instance above its turns, the CUDA arm not run (none on the host, or a `:cpu` row). A read in
which the CPU arm keeps no particle at any turn it reads judged nothing and is red by name
("nothing judged"). Each arm's losses against the 256-bit reference's are compared wherever
a verified reference runs, X judged or not.

The scale is the element-boundary scale of the reference's own run (`S_c(t)`, recorded by
the CPU route's elementwise plan; the reader asserts the plan from the run's receipts) for
G and X alike; with no reference, G takes the larger of the input's and the turn's.

Returns `violations` (each a sentence in the note's section 1 form, with every number: red),
`named` (NOT JUDGED and NOT RUN, with their reasons), `notes` (a declared instance within its
bounds), `alive` (the CPU arm's survivors per turn), `declared` (the instance's declaration,
or `nothing`), `members` (a line's declared members), `rows` (per turn and coordinate the
numbers), `declared_worst` (per turn the worst distance and CPU-CUDA difference over the
declaration's coordinates, for its bounds' re-reading), and with `witness = true` the
`witness` reading: the largest `d / (C_A(P) max(envX, 1))` over the declaration's bounded
coordinates, envX run for it (the stale-declaration tripwire, the note's section 4.1);
`verified` and `reference_check` (the reference's verification and its numbers,
`_exact_reference_check`), `no_route` (the kind's declared reason, or `nothing`), `losses`
(per turn of the CPU arm's series the particles gone and those an aperture stopped,
`_rounding_series`), `judged_turns` (the turns judged at all).
"""
function _rounding_read(label::AbstractString, element, ::Type{T}; turns::Integer, arms::Symbol=:both,
                        n::Integer=_CROSS_BACKEND_SUITE_PARTICLES, cuda=nothing, runtime_label=nothing,
                        witness::Bool=false, scale::Symbol=:element_boundary, cuda_series=nothing,
                        exact_build=nothing) where {T<:Union{Float32,Float64}}
    arms in (:both, :cpu) || throw(ArgumentError("_rounding_read: arms = $(repr(arms)); give :both or :cpu"))
    scale in (:element_boundary, :turn_end) || throw(ArgumentError("_rounding_read: scale = $(repr(scale)); give :element_boundary or :turn_end"))
    turns >= 1 || throw(ArgumentError("_rounding_read: $(turns) turns"))
    scale_kind = scale
    cpu = _contract_policy(CPUThreadsBackend)
    rng = _cross_backend_point_rng()
    base = _contract_default_initial_rep(n, T)
    violations = String[]; named = String[]; notes = String[]
    tag(t) = "$(label) [$(T), $(t) turn$(t == 1 ? "" : "s"), $(n) particles]"
    task_managed = _rounding_task_managed(element)
    judged = task_managed ? [turns] : collect(1:turns)
    # every turn not judged is named (the review lead RV-12): a task-managed kind is read at its last turn only
    if task_managed
        turns > 1 && push!(named, "$(tag(1)): NOT JUDGED: the class protocol refuses 1 turn " *
            "(a task-managed kind is measured by mutate and restore, which needs at least 2)")
        for t in 2:(turns - 1)
            push!(named, "$(tag(t)): NOT JUDGED: a task-managed kind is judged at its last turn only (one mutate-and-restore " *
                "run of $(turns) turns)")
        end
    end
    P1 = _rounding_spec_count(element)
    ops = _rounding_compiled_ops(element)
    # the member rule, G's (`_rounding_g`) and X's alike, at the read's turns (a survival gate reads them: RV2-10)
    dec = _rounding_declared_of(ops, T, P1; turns=turns)
    # Preserve the Gaussian ceilings on single elements in addition to X.
    frame = T === Float64 && P1 == 1 && length(ops) == 1 ? _rounding_frame(only(ops)) : nothing
    limits = _gaussian_rounding_limits(frame isa MisalignedElement ? _rounding_frame(frame.inner) : frame)
    declared = dec.declared
    line_members = dec.members
    member_words = _rounding_member_words(line_members)

    # ---- the runs
    losses = Dict{Int,Any}()
    C1 = _rounding_series(element, cpu, base, turns; rng=rng, losses=losses)
    C2 = _rounding_series(element, cpu, base, turns; rng=rng)
    G1 = nothing
    if cuda_series !== nothing
        G1 = cuda_series(C1)
    elseif arms === :cpu
        push!(named, "$(tag(turns)): CPU against CUDA NOT RUN: the row runs the CPU arm alone (arms = :cpu)")
    elseif cuda === nothing
        push!(named, "$(tag(turns)): CPU against CUDA NOT RUN: no CUDA arm (the CUDA half skips loudly)")
    else
        G1 = _rounding_series(element, cuda, base, turns; rng=rng)
    end
    # the CPU arm's losses an aperture stopped, noted (the suite's survivors check exempts these alone)
    for t in sort!(collect(keys(losses)))
        losses[t].stopped > 0 && push!(notes, "$(tag(t)): the CPU arm's beam: $(losses[t].stopped) particles stopped by an " *
                                              "aperture ($(losses[t].dead) gone in all)")
    end
    reason = _no_exact_route(element)
    exact = reason === nothing ? _rounding_exact_run(element, T, base, turns, runtime_label, rng, exact_build) :
                                 (big_el=nothing, ref=nothing, verified=false, problem=nothing, check="NOT RUN: no 256-bit route")
    reason === nothing || push!(named, "$(tag(turns)): exact check NOT RUN: no 256-bit route ($(reason))")
    exact.problem === nothing || push!(violations, "$(tag(turns)): $(exact.problem)")
    big_el = exact.big_el
    ref = exact.ref
    verified = exact.verified
    # ---- the members, lazily
    envT_runs = Ref{Any}(nothing)
    envT_series() = envT_runs[] === nothing ?
        (envT_runs[] = [_rounding_series(element, cpu, _rounding_member(base, m), turns; rng=rng) for m in 1:_ROUNDING_MEMBERS]) :
        envT_runs[]
    envX_runs = Ref{Any}(nothing)
    envX_series() = envX_runs[] === nothing ? (envX_runs[] = _with_exact_reference(T) do
            setprecision(BigFloat, 256) do
                [_rounding_series(big_el, cpu, _rounding_widen(_rounding_member(base, m), BigFloat), turns; rng=rng)
                 for m in 1:_ROUNDING_MEMBERS]
            end
        end) : envX_runs[]

    rows = Any[]
    alive = Dict{Int,Int}()
    declared_worst = Dict{Int,NamedTuple}()
    witness_reading = (ratio=0.0, coordinate=:none, turn=0, arm="none", envX=0.0, ulps=0.0)
    judged_turns = Int[]
    for t in judged
        c1, c2 = C1[t], C2[t]
        alive[t] = _rounding_alive(c1)
        bad = [String(c) for (k, c) in enumerate(_COORDINATE_NAMES) if !isequal(coordinate_arrays(c1)[k], coordinate_arrays(c2)[k])]
        isempty(bad) || push!(violations, "$(tag(t)): the CPU arm is not bitwise against itself in $(join(bad, ", ")) (determinism)")
        if alive[t] == 0
            push!(named, "$(tag(t)): NOT JUDGED: no survivor on the CPU arm")
            continue
        end
        push!(judged_turns, t)
        # above a declared instance's turns its bounds do not hold: X and the untouched check NOT JUDGED; G is judged
        # by `_rounding_g`, which names the turn NOT JUDGED where the declaration bounds CPU against CUDA in T
        above = declared !== nothing && t > declared.turns
        r = ref === nothing ? nothing : ref.snaps[t]
        S = ref === nothing ? collect(max.(_rounding_maxabs(base), _rounding_maxabs(c1))) :
                scale_kind === :turn_end ? collect(_rounding_maxabs(r)) : ref.scale[t]
        P = P1 * t
        CA = _rounding_C_A(P)
        g1 = G1 === nothing ? nothing : G1[t]
        dc = (r === nothing || !verified) ? nothing : _rounding_distance(c1, r, S, T)
        dg = (dc === nothing || g1 === nothing) ? nothing : _rounding_distance(g1, r, S, T)
        bounded = declared === nothing ? () : declared.coordinates
        # G: the one implementation (`_rounding_g`, the review lead RV-17), at this turn, in this reader's scale, its
        # members this reader's own series (tracked lazily, once for every turn)
        g = g1 === nothing ? nothing : _rounding_g(ops, base, c1, g1, nothing; turns=t, label=label, scale=S, nspecs=P1,
                                                   member_run=m -> envT_series()[m][t], declared_turns=turns)
        cc = g === nothing ? nothing : g.cc
        envT = g === nothing ? nothing : g.envT
        if g !== nothing
            append!(violations, g.violations)
            g.reason === nothing || push!(named, "$(tag(t)): G NOT JUDGED: $(g.reason)")
        end
        # each arm's losses against the reference's: compared wherever a verified reference runs, X judged or not (a
        # line holding a declared member, above a declared instance's turns: a loss is no rounding a declaration bounds;
        # the review lead RV-9)
        arms_d = dc === nothing ? () : dg === nothing ? (("CPU", dc),) : (("CPU", dc), ("CUDA", dg))
        for (arm, d) in arms_d
            lost = [(c, getfield(d, c).lost, getfield(d, c).gained) for c in _COORDINATE_NAMES if getfield(d, c).lost + getfield(d, c).gained > 0]
            isempty(lost) || push!(violations, "$(tag(t)): $(arm) loses or keeps particles the 256-bit reference does not (" *
                join(("$(c): $(l) lost, $(g) kept" for (c, l, g) in lost), "; ") * ")")
        end
        # X and the untouched check
        envX_ref = Ref{Any}(nothing)     # this turn's envX per coordinate, run once where first needed (a Ref: no boxed capture)
        if r !== nothing && verified && above
            push!(named, "$(tag(t)): exact check NOT JUDGED (and the untouched check NOT RUN): " * _rounding_above_turns_reason(declared))
        elseif r !== nothing && verified && !isempty(line_members)
            push!(named, "$(tag(t)): exact check NOT JUDGED (and the untouched check NOT RUN): the line holds a declared member: $(member_words)")
        elseif r !== nothing && verified
            if t <= 3
                for limit in limits, c in limit.coordinates, (arm, d) in arms_d
                    # A placement's own larger allowance still applies to
                    # the composed coordinate, as in the original merge.
                    c in bounded && _declared_exact(declared, T, c) !== nothing && continue
                    q = getfield(d, c).ulps
                    q <= limit.ulps || push!(violations,
                        "$(tag(t)): $(arm) $(c) $(_rounding_fmt(q)) ulps exceeds $(limit.ulps) ($(limit.row))")
                end
            end
            needX(c) = any(getfield(d, c).ulps > CA for (_, d) in arms_d)
            envX_at() = (envX_ref[] === nothing && (envX_ref[] = [maximum(getfield(_rounding_distance(m[t], r, S, T), cx).ulps for m in envX_series()) for cx in _COORDINATE_NAMES]); envX_ref[])
            for c in _COORDINATE_NAMES
                db = c in bounded ? _declared_exact(declared, T, c) : nothing
                if db !== nothing
                    # a bound scaled by max(envX, 1) (`exact_scaled`, as X's C_A(P)): envX run only where a reading
                    # exceeds the bound itself, category C above X_C as under X (unit D of the fourth session)
                    rows_words = "\"$(join(declared.todo_rows, "\", \""))\""
                    scaled = _declared_exact_scaled(declared, T, c)
                    e = (scaled && any(getfield(d, c).ulps > db for (_, d) in arms_d)) ? envX_at()[findfirst(==(c), _COORDINATE_NAMES)] : 1.0
                    if scaled && e > _ROUNDING_X_C
                        push!(named, "$(tag(t)): $(c)'s exact map is sensitive (envX $(_rounding_fmt(e)) > X_C = $(_ROUNDING_X_C)): category C, " *
                                     "judged by its observables, NOT JUDGED in ulps (its declared class's bound scales with envX, $(rows_words))")
                    else
                        lim = _declared_exact_limit(declared, T, c, e)
                        words = e == 1.0 && lim == db ? "$(db)" : "$(db) x max(envX $(_rounding_fmt(e)), 1) = $(_rounding_fmt(lim))"
                        for (arm, d) in arms_d
                            q = getfield(d, c).ulps
                            if q <= lim
                                push!(notes, "$(tag(t)): $(arm) $(c) $(_rounding_fmt(q)) ulps from exact, within its declared class's $(words) ($(rows_words))")
                            else
                                push!(violations, "$(tag(t)): $(arm) $(c) $(_rounding_fmt(q)) ulps of its scale from the 256-bit result exceeds its declared class's $(words) ($(rows_words))")
                            end
                        end
                    end
                    if witness
                        e = envX_at()[findfirst(==(c), _COORDINATE_NAMES)]
                        for (arm, d) in arms_d
                            ratio = getfield(d, c).ulps / (CA * max(e, 1.0))
                            ratio > witness_reading.ratio && (witness_reading = (ratio=ratio, coordinate=c, turn=t, arm=arm, envX=e, ulps=getfield(d, c).ulps))
                        end
                    end
                    continue
                end
                needX(c) || continue
                e = envX_at()[findfirst(==(c), _COORDINATE_NAMES)]
                if e > _ROUNDING_X_C
                    push!(named, "$(tag(t)): $(c)'s exact map is sensitive (envX $(_rounding_fmt(e)) > X_C = $(_ROUNDING_X_C)): category C, judged by its observables, NOT JUDGED in ulps")
                    continue
                end
                for (arm, d) in arms_d
                    q = getfield(d, c).ulps
                    q <= CA * max(e, 1.0) || push!(violations,
                        "$(tag(t)): $(arm) $(c) $(_rounding_fmt(q)) ulps of its scale from the 256-bit result exceeds C_A($(P)) x max(envX $(_rounding_fmt(e)), 1) = " *
                        "$(_rounding_fmt(CA * max(e, 1.0))): a design signal (category B): rewrite the formula from small quantities, or declare its class with its todo.md row")
                end
            end
            # the untouched check: derived from the exact map
            inp = base
            for (k, c) in enumerate(_COORDINATE_NAMES)
                c in bounded && continue
                rv = coordinate_arrays(r)[k]; x0 = coordinate_arrays(inp)[k]
                keep = [i for i in eachindex(rv) if isfinite(rv[i])]
                (isempty(keep) || !all(i -> rv[i] == big(x0[i]), keep)) && continue
                for (arm, rep) in (("CPU", c1), ("CUDA", g1))
                    rep === nothing && continue
                    av = coordinate_arrays(rep)[k]
                    moved = [i for i in keep if !isequal(av[i], x0[i])]
                    isempty(moved) && continue
                    worst = any(i -> !isfinite(av[i]), moved) ? Inf :
                            maximum(abs(Float64(big(av[i]) - big(x0[i]))) for i in moved)
                    push!(violations, "$(tag(t)): $(arm) moved $(c), which the exact map leaves untouched ($(length(moved)) particles, " *
                        "at most $(_rounding_fmt(worst / Float64(eps(T(S[k]))))) ulp of its scale)")
                end
            end
        end
        if declared !== nothing
            dw = 0.0; cw = 0.0
            for c in declared.coordinates
                dc === nothing || (dw = max(dw, getfield(dc, c).ulps))
                dg === nothing || (dw = max(dw, getfield(dg, c).ulps))
                cc === nothing || (cw = max(cw, getfield(cc, c).ulps))
            end
            declared_worst[t] = (d=dw, cc=cw)
        end
        for c in _COORDINATE_NAMES
            k = findfirst(==(c), _COORDINATE_NAMES)
            push!(rows, (t=t, c=c, scale=S[k], P=P, C_A=CA,
                         d_cpu=dc === nothing ? NaN : getfield(dc, c).ulps, d_cuda=dg === nothing ? NaN : getfield(dg, c).ulps,
                         cc=cc === nothing ? NaN : getfield(cc, c).ulps,
                         envT=envT === nothing ? NaN : envT[k], envX=envX_ref[] === nothing ? NaN : envX_ref[][k]))
        end
    end
    # a read with no particle the CPU arm keeps at any turn it reads judged nothing: never a pass (the review lead RV-9)
    isempty(judged_turns) && push!(violations, "$(tag(turns)): nothing judged: the CPU arm keeps no particle at any turn " *
                                               "the reader reads ($(join(judged, ", "))), so no rounding was compared")
    return (label=String(label), T=T, n=n, turns=turns, violations=violations, named=named, notes=notes, alive=alive,
            declared=declared, members=line_members, rows=rows, declared_worst=declared_worst, witness=witness_reading,
            verified=verified, reference=ref === nothing ? :none : :big256, reference_check=exact.check,
            losses=losses, judged_turns=judged_turns, no_route=reason)
end

"""
    _rounding_verdict(read; row_turns=read.turns) -> NamedTuple{(:green, :reasons, :named, :checks)}

THE rule the suite's rounding files (`rounding_suite_judge`, test/suite/common.jl) and the
triage (validation/rounding_triage.jl) apply to a read of `_rounding_read`: one function, so the
two cannot part (the simplification batch's review lead RV-11; the triage's copy exempted a
declared no-route reason from "the reference did not verify", the suite's did not). Green when
1. the row's turns are at least 1 (every lattice magnet of the row survives one pass);
2. the 256-bit reference verified, or the kind declares no route (`no_route`): NAMED, never
   passed and never red (the note's section 1, item 5; the read names it "exact check NOT
   RUN: no 256-bit route (<reason>)");
3. the CPU arm's beam loses no particle an aperture did not stop (`losses`, the task's loss
   record; the review lead RV-9: a row holding an aperture was exempt whole);
4. the read has no violation (G, X, the untouched check, the declared bounds, the arms'
   losses against the reference, a failed verification, a read that judged nothing).
`reasons` the failures in words (red); `named` the read's NOT JUDGED and NOT RUN sentences;
`checks` the four as Bools, in that order, for a caller asserting them one by one.
"""
function _rounding_verdict(r; row_turns::Integer=r.turns)
    turns_ok = row_turns >= 1
    reference_ok = r.verified || r.no_route !== nothing
    unattributed = sort!([t for (t, l) in r.losses if l.dead > l.stopped])
    reasons = String[]
    turns_ok || push!(reasons, "the row's turns are $(row_turns): a lattice magnet of the row does not survive one pass")
    reference_ok || push!(reasons, "no verified 256-bit reference")
    isempty(unattributed) || push!(reasons, "the CPU arm's beam loses particles no aperture stopped at turns $(unattributed)")
    append!(reasons, r.violations)
    return (green=isempty(reasons), reasons=reasons, named=r.named,
            checks=(turns=turns_ok, reference=reference_ok, losses=isempty(unattributed), violations=isempty(r.violations)))
end

# ---------------------------------------------------------------------------
# G, the generic rule: the one implementation, on the reader's runs and on a caller's
# ---------------------------------------------------------------------------

"""
    _rounding_g(ops, base, cpu_rep, cuda_rep, track_member; turns, label="the line", scale=nothing,
                member_run=nothing, nspecs=length(ops), declared_turns=turns)
        -> NamedTuple{(:judged, :violations, :diagnostic, :note, :summary, :reason, :cc, :envT)}

G, the generic rule (docs/design/rounding_simplification.md, section 1, item 2; the policy's
"CPU against CUDA within 32 x max(envT, 1)"), on `cpu_rep` and `cuda_rep`, the CPU and the
CUDA arm tracked from `base` over `turns`, `ops` the ops the line compiled to
(`_element_boundary_plan` of the task's physics line, or a runtime op alone). Per coordinate
the CPU-CUDA difference over the particles finite on both (`_rounding_distance`), in ulps in
`T` of the coordinate's scale, within `_ROUNDING_G x max(envT, 1)`; envT the largest distance
from the CPU arm of `_ROUNDING_MEMBERS` CPU runs from the inputs moved one ulp
(`_rounding_member`), run only where some difference exceeds `_ROUNDING_G` (lazy). The scale
is `scale` where given (the rounding reader's element-boundary scale), else the larger of the
input's and the CPU arm's largest |c| (no 256-bit run records an element-boundary scale on a
caller's runs). The members: `member_run(m)` where given (the reader's member series at the
judged turn), else `track_member(rep)`, which tracks a host rep on the CPU exactly as the CPU
arm was tracked, its RNG state set inside, and returns it.

Declared classes (`DeclaredClass`, `_declared_class`; the rule `_rounding_declared_of`, given
the `nspecs` element specs the ops stand for, the ops' declarations at `declared_turns`, the
turns the caller judges: the reader passes its read's, judging one turn at a time): a declared instance whose declaration bounds
CPU against CUDA in `T` holds the coordinates it bounds to that bound at or below its `turns`.
Above them a multi-spec girder falls back to the line rule and a single element
is NOT JUDGED. A line holding a member whose declaration bounds CPU against CUDA in
`T` is NOT JUDGED, named with the member and its docs/todo.md rows (the owner's answer 15 of
2026-12-11), unless each of the member's causes bounding CPU against CUDA floors a line's G
(`DeclaredClass`'s `cpu_cuda_line_floor`, the pitched frame): then the line is judged, each
coordinate such a cause names within the larger of G's bound and that cause's bound as it
applies (unit D of the rounding simplification batch's fourth session). NOT JUDGED also in a precision other than Float64 and Float32 and with no
particle finite on both arms. A particle lost on one backend only is a violation wherever
the beam is compared, its ulps judged or not (a loss is no rounding a declaration bounds):
then `judged` is true, `violations` names the loss and `reason` the NOT JUDGED of the ulps.
`violations` is the verdict where `judged`; otherwise `diagnostic` holds the differences G
would have read. `reason` is `nothing` where the ulps were judged, else why not (the words after the
note's tag); `cc` the per-coordinate differences (`_rounding_distance`'s rows; `nothing` in
another precision) and `envT` the members' largest distance per coordinate (`nothing` where
the members did not run), for a caller's table.

THE one implementation of G (the review lead RV-17): the element contract
(`_contract_rounding_verdict!`), the rounding reader (`_rounding_read`, at each judged turn
with its element-boundary scale and its member series), test/suite/cuda.jl's readers and
validation/tracking_backend_consistency.jl's runtime rows call it.
"""
function _rounding_g(ops, base, cpu_rep, cuda_rep, track_member; turns::Integer, label::AbstractString="the line",
                     scale=nothing, member_run=nothing, nspecs::Integer=length(ops), declared_turns::Integer=turns)
    cpu_h = _rounding_host(cpu_rep)
    cuda_h = _rounding_host(cuda_rep)
    T = eltype(coordinate_arrays(cpu_h)[1])
    n = length(coordinate_arrays(cpu_h)[1])
    tag = "$(label) [$(T), $(turns) turn$(turns == 1 ? "" : "s"), $(n) particles]"
    T in _CROSS_BACKEND_POINT_PRECISIONS || return (judged=false, violations=String[], diagnostic=String[],
        note="NOT JUDGED: $(tag): a $(T) beam; G holds in $(join(_CROSS_BACKEND_POINT_PRECISIONS, " and "))",
        summary="not compared", reason="a $(T) beam; G holds in $(join(_CROSS_BACKEND_POINT_PRECISIONS, " and "))", cc=nothing, envT=nothing)
    base_h = _rounding_host(base)
    S = scale === nothing ? collect(max.(_rounding_maxabs(base_h), _rounding_maxabs(cpu_h))) : collect(Float64, scale)
    cc = _rounding_distance(cuda_h, cpu_h, S, T)
    member_rep(m) = member_run === nothing ? track_member(_rounding_member(base_h, m)) : member_run(m)
    sentence(c, q) = "$(tag): CPU against CUDA $(c) $(_rounding_fmt(q)) ulps of its scale"
    measured = [sentence(c, getfield(cc, c).ulps) for c in _COORDINATE_NAMES if getfield(cc, c).ulps > 0]
    differences = join(("$(c)=$(_rounding_fmt(getfield(cc, c).ulps))" for c in _COORDINATE_NAMES), " ")
    lost = [(c, getfield(cc, c).lost + getfield(cc, c).gained) for c in _COORDINATE_NAMES if getfield(cc, c).lost + getfield(cc, c).gained > 0]
    lost_sentences = isempty(lost) ? String[] :
        ["$(tag): CPU against CUDA: a particle lost on one backend only (" * join(("$(c) on $(k)" for (c, k) in lost), ", ") * ")"]
    # the ulps not judged, for `why`: NOT JUDGED, unless a particle is lost on one backend only, which stays a violation
    function unjudged(why)
        isempty(lost_sentences) && return (judged=false, violations=String[], diagnostic=measured, note="NOT JUDGED: $(tag): " * why,
                                           summary=differences, reason=why, cc=cc, envT=nothing)
        return (judged=true, violations=lost_sentences, diagnostic=String[], summary=differences, reason=why, cc=cc, envT=nothing,
                note="judged: G is violated ($(length(lost_sentences)) sentence(s), $(tag)); its ulps NOT JUDGED: " * why)
    end
    both_finite = count(i -> all(k -> isfinite(coordinate_arrays(cpu_h)[k][i]) && isfinite(coordinate_arrays(cuda_h)[k][i]), 1:6), 1:n)
    both_finite == 0 && return unjudged("no particle is finite on both arms")
    dec = _rounding_declared_of(ops, T, nspecs; turns=declared_turns)
    # Once the frame's direct bound expires, preserve the line's G check.
    # In particular a pitched frame still supplies a floor only on the
    # coordinates it names. It must not suppress a discrepancy on pz.
    if nspecs > 1 && dec.declared !== nothing && turns > dec.declared.turns
        dec = (declared=nothing, members=[(only(ops), dec.declared)])
    end
    # a line's declared members: one whose CPU-against-CUDA causes all floor a line's G (`cpu_cuda_line_floor`, the
    # pitched frame's quantum) leaves the line judged, each coordinate its causes name within the larger of G's bound
    # and that floor; any other bounding CPU against CUDA in T leaves the line NOT JUDGED (the note's section 1, item 5)
    blocking = Tuple{Any,DeclaredClass}[]
    floors = Dict{Symbol,Tuple{Float64,String}}()
    for (op, d) in dec.members
        ks = [k for k in _declared_causes(d) if _declared_cpu_cuda(k, T) !== nothing]
        isempty(ks) && continue
        if all(k -> k.cpu_cuda_line_floor, ks)
            for k in ks, c in k.coordinates
                v = Float64(_declared_cpu_cuda(k, T, c))
                v > get(floors, c, (0.0, ""))[1] && (floors[c] = (v, k.regime))
            end
        else
            push!(blocking, (op, d))
        end
    end
    isempty(blocking) || return unjudged(_rounding_line_member_reason(blocking, T))
    declared = (dec.declared !== nothing && _declared_cpu_cuda(dec.declared, T) !== nothing) ? dec.declared : nothing
    declared !== nothing && turns > declared.turns && return unjudged(_rounding_above_turns_reason(declared))
    violations = copy(lost_sentences)
    envT = nothing
    cells = String[]
    for (k, c) in enumerate(_COORDINATE_NAMES)
        q = getfield(cc, c).ulps
        db = (declared !== nothing && c in declared.coordinates) ? _declared_cpu_cuda(declared, T, c) : nothing
        if db !== nothing
            push!(cells, "$(c)=$(_rounding_fmt(q)) (declared $(db))")
            q <= db || push!(violations, "$(sentence(c, q)) exceeds its declared class's $(db) (\"$(declared.regime)\", " *
                                         "docs/todo.md: $(_rounding_rows_words(declared)))")
            continue
        end
        fl = get(floors, c, nothing)
        if q <= _ROUNDING_G || (fl !== nothing && q <= fl[1])
            push!(cells, "$(c)=$(_rounding_fmt(q))" * (fl === nothing ? "" : " (a line member's floor $(_rounding_fmt(fl[1])))"))
            continue
        end
        if envT === nothing
            runs = [begin
                        d = _rounding_distance(_rounding_host(member_rep(m)), cpu_h, S, T)
                        [getfield(d, x).ulps for x in _COORDINATE_NAMES]
                    end for m in 1:_ROUNDING_MEMBERS]
            envT = [maximum(run[j] for run in runs) for j in 1:6]
        end
        e = envT[k]
        bound = max(_ROUNDING_G * max(e, 1.0), fl === nothing ? 0.0 : fl[1])
        push!(cells, "$(c)=$(_rounding_fmt(q)) (envT $(_rounding_fmt(e)), bound $(_rounding_fmt(bound)))")
        if fl !== nothing
            q <= bound || push!(violations, "$(sentence(c, q)) exceeds max($(_ROUNDING_G) x max(envT $(_rounding_fmt(e)), 1), " *
                                            "a line member's declared $(_rounding_fmt(fl[1])) (\"$(fl[2])\")) = $(_rounding_fmt(bound))")
            continue
        end
        # an envT of 0 beside a difference of many ulps: the members moved this output by nothing, which a coordinate
        # quantized by a larger intermediate (a pitched frame's momenta at ulp(sin pitch)) reads by chance (review
        # lead RV2-12, unit D of the fourth session): named beside the violation
        q <= bound || push!(violations, "$(sentence(c, q)) exceeds $(_ROUNDING_G) x max(envT $(_rounding_fmt(e)), 1) = " *
                                        "$(_rounding_fmt(bound)) (envT: $(_ROUNDING_MEMBERS) CPU runs, inputs moved one ulp)" *
                                        (e == 0 ? "; envT 0 beside $(_rounding_fmt(q)) ulps: no member moved $(c), so a difference " *
                                                  "quantized by a larger intermediate may have gone unsampled (RV2-12)" : ""))
    end
    summary = join(cells, " ") * " [$(T), $(turns) turn(s), scale: " *
              (scale === nothing ? "the larger of the input's and the last turn's" : "the element-boundary scale") * "; " *
              "G = $(_ROUNDING_G) x max(envT, 1)" * (declared === nothing ? "" : "; declared: \"$(declared.regime)\"") * "]"
    note = isempty(violations) ? "judged: within G" * (declared === nothing ? "" : " and its declared class") * " ($(tag))" :
                                 "judged: G is violated ($(length(violations)) sentence(s), $(tag))"
    return (judged=true, violations=violations, diagnostic=String[], note=note, summary=summary, reason=nothing, cc=cc, envT=envT)
end

# ---------------------------------------------------------------------------
# The declarations' rows: docs/todo.md's open rows
# ---------------------------------------------------------------------------

"""
    _todo_path() -> String
    _todo_text(path=_todo_path()) -> Union{String,Nothing}

Where the declarations' rows are read from, `docs/todo.md` in the package directory, and its
text; `nothing` where the file is absent (an installation without its docs: small
observation (7) of the rounding simplification batch's second session), so that a caller
skips the rows' tripwire loudly, by name, never reads an absent table as an empty one.
"""
_todo_path() = joinpath(pkgdir(@__MODULE__), "docs", "todo.md")
_todo_text(path::AbstractString=_todo_path()) = isfile(path) ? read(path, String) : nothing

"""
    _todo_open_rows(text=_todo_text()) -> Union{Dict{String,String},Nothing}

The rows of `docs/todo.md`'s table, title (the first cell, as written) to state (the second
cell), excluding a row whose state opens with "**closed" (a closed row moves to the archive;
one left in the table reads closed). A declaration's `todo_rows` must each be a key: a
declaration cannot outlive its row (the note's section 4.1). `nothing` where the text is
`nothing` (the file absent, `_todo_text`): the rows cannot be read, and the caller says so.
"""
function _todo_open_rows(text::Union{AbstractString,Nothing}=_todo_text())
    text === nothing && return nothing
    rows = Dict{String,String}()
    for line in eachline(IOBuffer(text))
        startswith(line, "| ") || continue
        cells = split(line, " | ")
        length(cells) >= 3 || continue
        title = strip(String(cells[1])[3:end])
        state = strip(String(cells[2]))
        (title == "item" || startswith(title, "---")) && continue
        startswith(lowercase(state), "**closed") && continue
        rows[title] = state
    end
    return rows
end

"""
    _rounding_declaration_problems(declared, witness; open_rows=_todo_open_rows()) -> Vector{String}

The declaration tripwires of the note's section 4.1 for one declaration (`DeclaredClass`),
given its witness's reading (`_rounding_read(...; witness=true).witness`, one inside
instance per declaration and precision): each of its `todo_rows` an open row of
`docs/todo.md` (`_todo_open_rows`; a declaration cannot outlive its row), and the witness
still beyond `C_A(P) x max(envX, 1)` on a coordinate the declaration bounds, as X itself
would read it (a declaration no longer needed is red, and the reader is seen to fire).
Empty when the declaration stands. `open_rows = nothing` (no `docs/todo.md`): the rows are
not checked here, and the caller names that skip (the suite's declarations testsets print
it and count it as a skip).
"""
function _rounding_declaration_problems(declared::DeclaredClass, witness; open_rows=_todo_open_rows())
    problems = String[]
    for row in (open_rows === nothing ? () : declared.todo_rows)
        haskey(open_rows, row) || push!(problems,
            "\"$(declared.regime)\" names the docs/todo.md row \"$(row)\", which is not an open row (closed or missing): " *
            "a declaration cannot outlive its row")
    end
    witness.ratio > 1 || push!(problems,
        "\"$(declared.regime)\": its witness reads $(_rounding_fmt(witness.ratio)) of C_A(P) x max(envX, 1) at most " *
        "($(witness.arm) $(witness.coordinate) $(_rounding_fmt(witness.ulps)) ulps at $(witness.turn) turns, envX " *
        "$(_rounding_fmt(witness.envX))): within X, the declaration is no longer needed (a stale declaration)")
    return problems
end

# ---------------------------------------------------------------------------
# The instance set
# ---------------------------------------------------------------------------

"""
    _rounding_case_l(T, ncell; order=2, nst=1) -> Tuple

Case L, the BBSCL ring of `_cuda_split_point_lines` (a thin RF cavity and `ncell` cells of
ten elements), in `T`, its magnets at integrator `order` with `nst` body steps; at 8 cells,
order 2, nst 1 the contracts' case L (the suite holds the two keys equal). The instance
set's case L rows (8 and 32 cells, the CPU arm alone: their CUDA compile is minutes) and
the element-boundary scale's witness (16 cells, order 4; docs/design/rounding_simplification.md,
section 5).
"""
function _rounding_case_l(::Type{T}, ncell::Integer; order::Integer=2, nst::Integer=1) where {T}
    P(s) = _cross_backend_in_precision(s, T)
    beta0, _ = reference_beta_gamma(275.0e9, PMASS_EV)
    angle = 2pi / 16
    qf = P(QuadrupoleSpec(; L=0.5, k1=0.36, nst=nst, integrator_order=order, fringe=:none))
    qd = P(QuadrupoleSpec(; L=0.5, k1=-0.36, nst=nst, integrator_order=order, fringe=:none))
    sf = P(SextupoleSpec(; L=0.2, k2=1.0, nst=nst, integrator_order=order, fringe=:none))
    sd = P(SextupoleSpec(; L=0.2, k2=-2.0, nst=nst, integrator_order=order, fringe=:none))
    d18, d20 = P(DriftSpec(; L=1.8)), P(DriftSpec(; L=2.0))
    bend = P(SBendSpec(; L=3.0, angle=angle, nst=nst, integrator_order=order, bend_fringe=true, fringe=:none))
    rf = P(ThinRFCavitySpec(320 * beta0 * 299792458.0 / (8 * 15.0); voltage=2.0e6, e0=275.0e9, mc2=PMASS_EV,
                            charge=1, phase=0.0))
    return (rf, ntuple(i -> (qf, sf, d18, bend, d20, qd, sd, d18, bend, d20)[mod1(i, 10)], 10 * ncell)...)
end

# A stored kernel tracked inside its owner as one slice (from `ElementMeta.stored_kernel_of`).
function _rounding_owned(kind::Symbol, spec)
    owner = ELEMENT_META_BY_KIND[kind].stored_kernel_of
    owner === nothing && return spec
    owner === :gaussian_strong_beam && return GaussianStrongBeamSpec(; thin=spec, ns=1)
    throw(ArgumentError("_rounding_owned: a stored kernel of :$(owner); teach the rounding instance set its owner"))
end

# The lattice magnets an instance's compiled line holds, each as the line tracks it: a magnet in a placement wrap
# (`MisalignedElement`, `RefTilted`) is the wrap, its frame change included in the survival check (`_survival_magnet`,
# `_lattice_survives(::MisalignedElement, turns)`; unit D of the batch's fourth session, its reviewer's finding: the
# displaced beam of a strong translated magnet dies where the bare magnet's probes survive); a turn-modulated element
# its nominal base's. Check a placed magnet assembly with a common probe scale as a whole
# in addition to its members. Opposite kicks can cancel at the exit (`_placed_survival_magnet`).
function _rounding_magnets(ops)
    out = Any[]
    for op in ops
        inner = op
        _survival_magnet(op) === nothing || push!(out, op)
        while inner isa Union{MisalignedElement,RefTilted,TurnModulated}
            inner = inner isa TurnModulated ? _turn_numeric(inner.base) : inner.inner
        end
        inner isa CompositeLine && append!(out, _rounding_magnets(_element_boundary_plan(inner)))
    end
    return out
end

# `_ROUNDING_SURVIVAL`, the survival check the set's turns and the lattice magnets' declaration gate read alike (one
# route, review lead RV2-10), is defined beside `_lattice_survives` (src/elements/lattice_magnets.jl).

"""
    _rounding_survival_turns(element, stated=3) -> Int

The largest turn count up to `stated` at which every lattice magnet the instance holds
survives as the line tracks it (`_rounding_magnets`: a misaligned or design-rolled magnet with
its frame change, a placed straight magnet line both whole and by member;
`_lattice_survives <= _LATTICE_SURVIVAL_THRESHOLD`, through `_ROUNDING_SURVIVAL`),
a field-free curved frame exempt (`_lattice_survival_exempt`): the instance table's turns
(the owner's answer 5 of 2026-12-11; the census's `U0/out/table_turns_025.out`), each
pinned (`_ROUNDING_ROW_TURNS`); 0 when a magnet fails at one pass.
"""
function _rounding_survival_turns(el, stated::Integer=3)
    magnets = [m for m in _rounding_magnets(_rounding_compiled_ops(el)) if !_lattice_survival_exempt(m)]
    survives = _ROUNDING_SURVIVAL[]
    for t in stated:-1:1
        all(m -> survives(m, t) <= _LATTICE_SURVIVAL_THRESHOLD, magnets) && return t
    end
    return 0
end

# One row of the instance set: its turns the largest count up to `stated` at which its lattice magnets survive, one for
# a line holding an accelerating cavity (single-pass: the task refuses a second traversal), whether it holds an aperture.
function _rounding_add!(out, label, el; arms::Symbol=:both, runtime_label=nothing, stated::Integer=3)
    single_pass = !(el isa AbstractTrackOp) && TrackingTask(el isa Tuple ? el : (el,)).has_accelerating_cavity
    push!(out, (label=String(label), element=el, turns=_rounding_survival_turns(el, single_pass ? 1 : stated), arms=arms,
                runtime_label=runtime_label, aperture=any(op -> op isa Aperture, _rounding_compiled_ops(el))))
    return out
end

"""
    _ROUNDING_ROW_TURNS

The instance set's turns, pinned (the note's section 2, "the table's (3 unless stated)"; the
first review pass's lead RV-14): every row whose turns are not 3, by label, in both precisions;
a row not listed runs 3 turns. A row's turns are DERIVED at build (`_rounding_survival_turns`:
the largest count up to its stated turns, 3 or the row's own, 1 for a line holding an
accelerating cavity, at which every lattice magnet it holds survives) and asserted equal to
this value (`_rounding_turns_problems`), so a magnet surviving one pass less or one more than
its row's turns makes the set's build red by name instead of moving the row's turns silently.
Values read on df4f7f0 (`docs/history/simplification_batch_s3_2026_12_12_evidence/F4/`).
"""
const _ROUNDING_ROW_TURNS = Dict{String,Int}(
    # a line holding an accelerating cavity: one pass (the task refuses a second traversal)
    "class point: thin_accelerating_cavity" => 1,
    "example: thin_accelerating_cavity" => 1,
    "accelerating cavity thick" => 1,
    "accelerating cavity zero voltage, thin" => 1,
    "accelerating cavity zero voltage, thick" => 1,
    # stated: the backend-consistency script's composed line at its beam's 2 turns
    "the backend-consistency script's composed line" => 2,
    # the survival check: the magnets' last surviving pass below 3
    "drift-kick body, 0.5 rad per body step" => 1,
    "drift-kick pure dipole under Forest-Ruth, 0.6 rad per step, at the 1.2 rad per pass edge" => 2,
    "drift-kick pure dipole under Forest-Ruth, beyond the 1.2 rad per pass edge" => 2,
    "drift-kick body at order 2, just beyond the survival threshold at 3 turns" => 2,
    "added: strong long magnet dk o4 L2.5 k1 2.5 nst8" => 2,
    "added: strong long magnet dk o2 L2.5 k1 2.5 nst8" => 2,
    "added: strong long magnet exact twin o4 L2.5 a0.2 k1 2.5 nst8" => 2,
    "added: strong long magnet straight quadrupole o4 L2.5 k1 2.5 nst8" => 2,
    # unit D of the batch's fourth session: the translated strong quadrupole (F7), its displaced beam dying at its second
    # turn (survival read through the misalignment), and the 48-step body (RV2-10)
    "quadrupole of 2.5 m, k1 2.5, order 4, at x and y offsets 0.45 mm (F7)" => 1,
    "exact sbend of 3 m, 0.3 rad, k1 1, 48 steps, order 4, surviving 2 turns (RV2-10)" => 2,
    "quadrupole of 2 m, k1 2.5, order 4, at x and y offsets 0.45 mm (the translation's px)" => 2,
)

"""
    _ROUNDING_STREAM_IDS

The drawing rows' stream ids (the first review pass's lead RV-15): one fixed explicit id per
row whose element or rule holds a counter-RNG stream, so the row is one instance in every
build (two whole builds in one process, a row built alone through `labels=` and the whole
set's, the Float64 and the Float32 set). Each id is claimed at construction by its row's
class (`WhiteNoise`: `:turn_rule`; `LumpedRadSpec`: `:lumped_radiation`; `claim_rng_id!`),
silently again at every rebuild (one class reusing its id), and is unheld before the claim
by construction: `0x726f756e64` ("round" in ASCII) in the top five bytes puts it about 8.2e18
above an automatic counter that issues one id per consumer, and no other site of Octopus or
its suite claims that band. Until this table the rows took
`_unheld_rng_id(_GLOBAL_RNG_ID_COUNTER[] + 1_000_000)` (the two rules) or an automatic id at
construction (the four radiation rows): another realisation in each build.
"""
const _ROUNDING_STREAM_IDS = Dict{String,UInt64}(
    "rf modulated" => 0x726f756e64000001,
    "crab modulated" => 0x726f756e64000002,
    "radiation exciting" => 0x726f756e64000003,
    "radiation exciting in maps" => 0x726f756e64000004,
    "radiation damping in maps" => 0x726f756e64000005,
    "radiation neither" => 0x726f756e64000006,
)

"""
    _rounding_turns_moved(rows) -> Vector{NamedTuple{(:label, :pinned, :derived)}}

Each row of the instance set whose derived turns (`_rounding_survival_turns`) differ from its
pinned turns (`_ROUNDING_ROW_TURNS`, 3 for a row the table does not list), with both values,
in the set's order. Empty when every row holds its pin.
"""
function _rounding_turns_moved(rows)
    out = NamedTuple{(:label, :pinned, :derived),Tuple{String,Int,Int}}[]
    for r in rows
        pinned = get(_ROUNDING_ROW_TURNS, r.label, 3)
        r.turns == pinned || push!(out, (label=r.label, pinned=pinned, derived=r.turns))
    end
    return out
end

"""
    _rounding_turns_stale(rows) -> Vector{String}

Each label of the turns table (`_ROUNDING_ROW_TURNS`) or the stream-id table
(`_ROUNDING_STREAM_IDS`) that the WHOLE set `rows` does not hold, in words (a renamed row
leaves no stale pin). Empty when every label is held.
"""
function _rounding_turns_stale(rows)
    out = String[]
    held = Set(r.label for r in rows)
    for (what, table) in (("_ROUNDING_ROW_TURNS", _ROUNDING_ROW_TURNS), ("_ROUNDING_STREAM_IDS", _ROUNDING_STREAM_IDS))
        for label in sort!(collect(setdiff(keys(table), held)))
            push!(out, "$(what) names $(repr(label)), which the set does not hold")
        end
    end
    return out
end

"""
    _rounding_turns_problems(set) -> Vector{String}

The moved and stale pins of a built set (`_rounding_instance_set`'s `moved` and `stale`), in
words: each moved row, its pinned and its derived turns; each stale table label. Empty when
every row holds.
"""
_rounding_turns_problems(set) =
    vcat(["$(repr(m.label)) pinned at $(m.pinned) turns, derived $(m.derived)" for m in set.moved], set.stale)

"""
    _rounding_instances(T; labels=nothing) -> Vector{NamedTuple{(:label, :element, :turns, :arms, :runtime_label, :aperture)}}

THE instance set the suite's rounding files judge (docs/design/rounding_simplification.md,
section 2), in `T` (Float64 or Float32), and the backend-consistency script's CUDA arm
judges by G through the element contract (every row but the `:cpu` ones):

- every registered kind's class point (`_example_measurement_point`, a stored kernel inside
  its owner as one slice), read off the registry, labelled `class point: <kind>`, and the
  registry example of each kind whose point is frozen (`_FROZEN_EXAMPLE_POINTS`), labelled
  `example: <kind>`;
- the measured rows of plan steps 6 to 9d the row rule keeps (unit U0, `U0/out/rowrule.out`:
  166 rows per precision; an edge's inside row is kept only where the edge survives as a
  declared class's guard or read within a factor 2 of its bound), a runtime row with its
  label for its 256-bit build (`_cross_backend_runtime_rows`);
- the rows the census and the owner's answers add (`added: ...`): the strong long magnets,
  the faces' twins with b0 and kn[1], the strong beam across eta, the drift-kick dipoles off
  h, the exact sector bends, the fingerprint's misaligned bend and its decomposition, the
  bodies of many steps, the pitches and translations of the declared ranges' onsets, case L
  at 32 cells;
- the rounding triage's backlog rows (`backlog: ...`), case L at 8 cells among them.

Each row `(label, element, turns, arms, runtime_label, aperture)`: `turns` the largest count
up to the row's stated turns (3, or 2 for the backend-consistency script's composed line, its
beam's, the census's) at which every lattice magnet it holds survives
(`_rounding_survival_turns`), 1 for a line holding an accelerating cavity, and equal to the
row's pinned turns (`_ROUNDING_ROW_TURNS`, 3 unless listed; a row whose derived turns moved
makes the build throw, naming it, its pinned and its derived turns: the validation scripts'
refusal; the suite builds through `_rounding_instance_set`, which reports the moved rows
instead, so one moved pin is one red and the other rows are judged); `arms` `:both` or
`:cpu` (case L: X on the CPU arm alone, its CUDA compile is minutes); `aperture` whether the
instance holds an aperture (the survivors check exempts the losses an aperture stops, read from
the task's loss record, not the row).
Every row is built in `T`: a spec through `_cross_backend_in_precision` (a line with its
members), a runtime row from its spec in `T`, a turn table in `T`; the Float32 set is the
Float64 set label for label.

`labels`, a collection of labels, builds those rows alone, in the set's order, each exactly as
the whole set builds it: a row not named is not compiled, its survival turns are not tracked,
and the survival edge's bisection and case L's lines run only for a row that names them (a
caller running a few rows, the triage's quick mode, skips the minutes of the whole set's
build). A label the set does not hold is refused by name, as is one label given bare. A row
that draws holds a fixed stream id (`_ROUNDING_STREAM_IDS`), so a row is one instance in every
build: alone or in the whole set, the first build of a process or a later one.
"""
function _rounding_instances(::Type{T}; labels=nothing) where {T<:Union{Float32,Float64}}
    set = _rounding_instance_set(T; labels=labels)
    # every row's turns are its pinned turns (lead RV-14): a moved survival is red by name, never a quieter row
    problems = _rounding_turns_problems(set)
    isempty(problems) || error("_rounding_instances: the set in $(T) does not hold its pinned turns (`_ROUNDING_ROW_TURNS`, " *
                               "3 unless listed; a row's turns derived by the survival check, `_rounding_survival_turns`): " *
                               join(problems, "; ") * ". A magnet that survives one pass less or more than its row states is a " *
                               "finding: find what moved its survival before re-pinning the row")
    return set.rows
end

"""
    _rounding_instance_set(T; labels=nothing) -> (rows, moved, stale)

The instance set `_rounding_instances(T; labels)` builds, with its moved pins reported rather
than refused (the second review pass's lead RV-11: a refusal made every testset of a rounding
file error at its first read of the set, so one moved pin hid every other row's verdict).
`moved` (`_rounding_turns_moved`) lists each row whose derived turns differ from its pin, with
both; such a row stays in `rows` at `min(pinned, derived)` turns (its pinned turns, or the
fewer it now survives: never a reading over a dying beam). `stale` (`_rounding_turns_stale`,
the whole set only, empty for a `labels` build) names each pin table label the set does not
hold. The suite's cache reads this form, its turns testset red by name per moved row and per
stale label; `_rounding_instances` refuses either.
"""
function _rounding_instance_set(::Type{T}; labels=nothing) where {T<:Union{Float32,Float64}}
    labels isa AbstractString && throw(ArgumentError("_rounding_instances: `labels` is a collection of labels, " *
                                                     "not one label: write labels=[$(repr(labels))]"))
    wanted = labels === nothing ? nothing : Set{String}(String(l) for l in labels)
    keep(label) = wanted === nothing || label in wanted
    P(s) = _cross_backend_in_precision(s, T)
    out = NamedTuple{(:label, :element, :turns, :arms, :runtime_label, :aperture)}[]
    for k in sort!(collect(keys(ELEMENT_META_BY_KIND)))
        label = "class point: $(k)"
        keep(label) && _rounding_add!(out, label, P(_rounding_owned(k, _example_measurement_point(k))))
    end
    for k in sort!(collect(keys(_FROZEN_EXAMPLE_POINTS)))
        label = "example: $(k)"
        keep(label) && _rounding_add!(out, label, P(_rounding_owned(k, ELEMENT_META_BY_KIND[k].example)))
    end
    # A value at an edge as T holds it: the largest T at or below it (in Float64 the value itself), so a Float32 row
    # rounded above the value does not leave the range it stands for.
    edge_in(e) = (t = T(e); Float64(t) > e ? Float64(prevfloat(t)) : e)
    # The defocusing gradient of an order-2 drift-kick sector body (angle 0.3, nst 4) whose survival check over 3
    # turns (`_lattice_survives`) lies just beyond `_LATTICE_SURVIVAL_THRESHOLD`, bisected on the row as built in T
    # (it grows with |k1| there).
    function survival_edge_k1()
        survives = _ROUNDING_SURVIVAL[]
        surv(k1) = survives(compile_runtime(P(SBendSpec(L=1.0, angle=0.3, k1=k1, nst=4, bend_model=:drift_kick))), 3)
        target = _LATTICE_SURVIVAL_THRESHOLD * (1 + 1.0e-4)
        lo, hi = -1.0, -4.0
        (surv(lo) < target < surv(hi)) || error("survival_edge_k1: the bracket (-1, -4) no longer holds the threshold $(target)")
        for _ in 1:60
            mid = (lo + hi) / 2
            surv(mid) <= target ? (lo = mid) : (hi = mid)
        end
        return hi
    end
    zpz_map = [1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0; 0 0 0 0 1.0 -20.0; 0 0 0 0 0 1.0]
    coupled = transverse_covariance(; beta=(1.0, 1.0), sigma=(1.0e-4, 1.0e-4))
    coupled[1, 4] = coupled[4, 1] = 0.3 * sqrt(coupled[1, 1] * coupled[4, 4])
    maps = (; beta=(0.7, 0.9, 1.1), alpha=(0.2, -0.1, 0.05), zeta=(0.01, -0.02, 0.03, -0.04),
              eta=(0.05, -0.06, 0.07, -0.08), R=(0.01, 0.02, -0.015, 0.005))
    # a nearly round beam of roundness `eta` (beta (1, 1), alpha 0: eta the same at every S)
    near_round(eta; sigma=100.0e-6, kbb=1.0e-8, kw...) = GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=kbb,
        beta=(1.0, 1.0), sigma=(sigma * sqrt((1 + eta) / (1 - eta)), sigma), kw...))
    stream(label) = _ROUNDING_STREAM_IDS[label]     # a drawing row's fixed stream id (lead RV-15)
    rows = Any[
        # lattice magnets: the straight drift at two lengths, the curved frame, the fringes, the faces
        ("drift L=0.35", DriftSpec(L=0.35)),
        ("drift L=100", DriftSpec(L=100.0)),
        ("drift curved", DriftSpec(L=0.35, h=0.02)),
        ("quad fringe+offset", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, fringe=:all, va=0.03, vs=1.0e-4, x_offset=1.0e-4)),
        ("sext tilt", SextupoleSpec(L=0.25, k2=6.0, nst=2, tilt=0.01)),
        ("sbend fringe ref_tilt", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.02, e2=0.015, fringe=:all, nst=2, ref_tilt=0.05)),
        ("sbend pole faces 0.1", SBendSpec(L=1.1, angle=0.198, e1=0.1, e2=0.1, nst=4)),
        ("sbend quarter turn (F-162)", SBendSpec(L=1.0, h=2.5, b0=2.5)),
        ("quad pole face, no dipole (F-162)", QuadrupoleSpec(L=0.3, k1=1.2, e1=0.1)),
        ("quad pole face with dipole", QuadrupoleSpec(L=0.3, k1=1.2, kn=(0.1,), e1=0.1)),
        ("quad pole face, dipole 1e-9 (R1-4)", QuadrupoleSpec(L=0.3, k1=1.2, kn=(1.0e-9,), e1=0.1)),
        ("quad pole faces 0.5, every fringe", QuadrupoleSpec(L=0.4, k1=0.8, e1=0.5, e2=0.5, fringe=:all, nst=2)),
        # pole faces with the soft-edge quadrupole fringe RUNNING between the two face maps (va, vs != 0; plan step 8's
        # review lead R1-8, fix unit FX-KR: until its momentum update between the face maps was an increment the
        # backends parted 70 to 650 times further here than with that fringe the identity)
        ("quad pole faces 0.49/0.45, every fringe, soft edge", QuadrupoleSpec(L=0.3, k1=1.2, e1=0.49, e2=0.45, fringe=:all, va=0.03, vs=1.0e-4, nst=2)),
        ("skew quad pole faces 0.3, every fringe, soft edge", QuadrupoleSpec(L=0.3, kn=(0.0, 1.2), ks=(0.0, 0.3), e1=0.3, e2=0.3, fringe=:all, va=0.03, vs=1.0e-4, nst=2)),
        ("sbend k1 pole faces 0.1, every fringe, soft edge", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.1, e2=0.1, fringe=:all, va=0.03, vs=1.0e-4, nst=2)),
        ("sbend stepped, 0.75 rad per body step (R1-3)", SBendSpec(L=1.0, h=3.0, b0=3.0, k1=0.1, nst=2)),
        # inside the kicked bodies' documented edge, 3 rad per pass below 32 steps (unit D of the batch's fourth session,
        # `_DECLARED_QUARTER_TURN`'s note: B from about 6 rad per pass, 12.4 with 8 to 24 steps; this body 0.69 / 0.57 of
        # C_A max(envX, 1), Float64 / Float32, at 2000 particles, `D/out/kicktotal_*`)
        ("sbend stepped with a gradient, 3 rad per pass in 8 steps", SBendSpec(L=1.0, h=3.0, b0=3.0, k1=0.1, nst=8)),
        # SAD's hard-edge dipole fringe (plan step 7 (c), `bend_fringe_model = :sad`) on a bend, a faced bend and a
        # straight magnet with a dipole
        ("sbend, SAD fringe", SBendSpec(L=1.1, angle=0.198, bend_fringe_model=:sad)),
        ("sbend, SAD fringe, pole faces 0.1, every fringe",
         SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.1, e2=0.1, fringe=:all, nst=2, bend_fringe_model=:sad)),
        ("quad with a dipole, SAD fringe",
         QuadrupoleSpec(L=0.4, k1=0.8, kn=(0.05,), nst=2, bend_fringe=true, bend_fringe_model=:sad)),
        # SAD's soft edge beside its hard edge (plan step 8: `:sad` with fint*hgap, F_B = 12 FINT HGAP), and its extent
        # below 1.2e-9 m and above 1.2 m, beyond the extents plan step 8 measured
        ("sbend, SAD fringe with a soft edge",
         SBendSpec(L=1.1, angle=0.198, fint1=0.5, hgap1=0.03, fint2=0.5, hgap2=0.03, bend_fringe_model=:sad)),
        ("sbend, SAD fringe with a soft edge, pole faces 0.1, every fringe",
         SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.1, e2=0.1, fringe=:all, nst=2, fint1=0.5, hgap1=0.03, fint2=0.5, hgap2=0.03,
                   bend_fringe_model=:sad)),
        ("quad with a dipole, SAD fringe with a soft edge",
         QuadrupoleSpec(L=0.4, k1=0.8, kn=(0.05,), nst=2, bend_fringe=true, fint1=0.5, hgap1=0.03, bend_fringe_model=:sad)),
        ("sbend, SAD soft edge below its smallest measured extent",
         SBendSpec(L=1.1, angle=0.198, fint1=0.5, hgap1=1.2e-9 / 6 * (1 - 1.0e-6), fint2=0.5,
                   hgap2=1.2e-9 / 6 * (1 - 1.0e-6), bend_fringe_model=:sad)),
        ("sbend, SAD soft edge beyond its largest measured extent",
         SBendSpec(L=1.1, angle=0.198, fint1=0.5, hgap1=1.2 / 6 * (1 + 1.0e-6), fint2=0.5,
                   hgap2=1.2 / 6 * (1 + 1.0e-6), bend_fringe_model=:sad)),
        # a body turning a quarter turn per body step WITH pole faces (the review's lead S1-2)
        ("sbend quarter turn with pole faces", SBendSpec(L=1.0, h=2.5, b0=2.5, e1=0.05)),
        # the bends' turn per pass and per body step on each side of the values plan step 6 (FX1) measured: 1.2 rad per
        # pass, the quarter turn per body step (`_DECLARED_QUARTER_TURN`, the declaration's guard) and the half turn;
        # the face angle beyond 0.1 and 0.5 rad
        ("curved drift, 0.5 rad per pass", DriftSpec(L=1.0, h=0.5)),
        ("sbend at the 1.2 rad per pass edge", SBendSpec(L=1.0, h=edge_in(1.2), b0=edge_in(1.2))),
        ("sbend beyond the 1.2 rad per pass edge", SBendSpec(L=1.0, h=1.2 * (1 + 1.0e-6), b0=1.2 * (1 + 1.0e-6))),
        # (the edge as T holds it: the guard compares in the magnet's precision, small observation (4) of the batch's
        # second session; the row just under it the next T below it)
        ("sbend just under the quarter-turn edge", SBendSpec(L=1.0, h=Float64(prevfloat(T(_DECLARED_QUARTER_TURN))),
                                                            b0=Float64(prevfloat(T(_DECLARED_QUARTER_TURN))))),
        ("sbend at the quarter-turn edge", SBendSpec(L=1.0, h=_DECLARED_QUARTER_TURN, b0=_DECLARED_QUARTER_TURN)),
        ("sbend at the half-turn edge", SBendSpec(L=1.0, h=edge_in(3.14), b0=edge_in(3.14))),
        ("sbend beyond the half-turn edge", SBendSpec(L=1.0, h=3.14 * (1 + 1.0e-6), b0=3.14 * (1 + 1.0e-6))),
        ("sbend fringes, faces beyond the 0.1 rad edge", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.1 * (1 + 1.0e-6), e2=0.1, fringe=:all, nst=2)),
        ("sbend fringes, faces beyond the 0.5 rad edge", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.5 * (1 + 1.0e-6), e2=0.5, fringe=:all, nst=2)),
        # a FIELD-FREE magnet with pole faces (no field sets px's scale; the review's lead S1-3): a drift, whose pair
        # is left out at compile where it is the identity in exact arithmetic (`_face_pair_is_identity`, plan step
        # 8), and a bend of angle 1e-9 beyond 0.5 rad
        ("drift, both pole faces at 0.1 rad (the pair left out)", DriftSpec(L=0.5, e1=edge_in(0.1), e2=edge_in(0.1))),
        ("drift, an entry pole face at 0.5 rad (the pair left out)", DriftSpec(L=0.5, e1=edge_in(0.5))),
        ("bend of angle 1e-9, a pole face beyond the 0.5 rad edge", SBendSpec(L=0.5, angle=1.0e-9, e1=0.5 * (1 + 1.0e-6))),
        # Plan step 9b unit DK: the drift-kick body (`bend_model = :drift_kick`; the curved drift's turn composed with
        # the kick's design term, `_dk_design`), the rounding triage's instance (each backend 3000 ulps of scale from
        # its 256-bit result before the rewrite), the body alone, a weaker (0.00125 rad) and a stronger (0.5 rad) turn
        # per body step, integrator order 4, the curved potential, and both sides of the route's K0 switch
        # (`_DK_ROUTE_KAPPA`)
        ("drift-kick body, faces 0.05 and fint (the triage's instance)",
         SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
        ("drift-kick body", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick)),
        ("drift-kick body, 0.00125 rad per body step", SBendSpec(L=1.0, angle=0.01, nst=4, bend_model=:drift_kick)),
        ("drift-kick body, 0.5 rad per body step", SBendSpec(L=1.0, angle=1.0, nst=1, bend_model=:drift_kick)),
        ("drift-kick body, integrator order 4", SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick)),
        ("drift-kick combined-function body", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4, bend_model=:drift_kick)),
        ("curved multipole, K0 at h/2 (the drift-kick body)", MultipoleSpec(L=1.0, h=0.1, kn=(0.05,), nst=4)),
        ("curved multipole, K0 under h/2 (the plain body)", MultipoleSpec(L=1.0, h=0.1, kn=(0.0499,), nst=4)),
        # Plan step 9b, unit WB: the body's path-length excess where its chord form acts at weak fields (the rounding
        # triage's weak bend, `dphi / b0`, 282 to 2.69e6 ulps of z's scale from exact before), without pole faces:
        # sector bends of 1e-5, 1e-7 and 1e-9 rad, a straight-frame bend of b0 = 2e-9, and a weak curved frame on
        # both sides of `_lattice_bend`'s switch |b0| = |h|/2 (the departure form and the frame-arc form)
        ("sbend angle 1e-5, no pole faces", SBendSpec(L=0.5, angle=1.0e-5)),
        ("sbend angle 1e-7, no pole faces", SBendSpec(L=0.5, angle=1.0e-7)),
        ("sbend angle 1e-9, no pole faces", SBendSpec(L=0.5, angle=1.0e-9)),
        ("straight-frame bend b0 2e-9", SBendSpec(L=0.5, h=0.0, b0=2.0e-9)),
        ("weak curved frame h 2e-5, b0 1.1e-5 (departure form)", SBendSpec(L=0.5, h=2.0e-5, b0=1.1e-5)),
        ("weak curved frame h 2e-5, b0 0.9e-5 (frame-arc form)", SBendSpec(L=0.5, h=2.0e-5, b0=0.9e-5)),
        # Plan step 9b fix unit FXR (the review's lead R1-3): where unit WB's chord form acted hardest, a STRAIGHT
        # magnet with a dipole component at a moderate b0 (on 76e8c4a z 218 / 183 ulps of scale from its 256-bit
        # result on both backends, Float64 / Float32)
        ("straight quadrupole with b0 0.01, order 4 (the chord form)", QuadrupoleSpec(L=0.4, k1=1.7, b0=0.01, nst=4, integrator_order=4)),
        ("straight sextupole with b0 -0.02, order 4 (the chord form)", SextupoleSpec(L=0.3, k2=5.0, b0=-0.02, nst=3, integrator_order=4)),
        # Plan step 9b fix unit FXR (the review's lead R1-2): the drift-kick body under the Forest-Ruth integrator, the
        # review's instance (k1 1.0, nst 3)
        ("drift-kick body under Forest-Ruth, k1 1.0, nst 3 (R1-2)", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
        # the second review pass (R2-1): a kick carrying more than the dipole and a normal gradient (a skew gradient,
        # a sextupole), the declared class's inside rows (`_declared_class(::LatticeMagnet)`)
        ("drift-kick body under Forest-Ruth with a skew gradient k1s 1, 0.1 rad per step",
         SBendSpec(L=1.0, angle=0.3, k1s=1.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
        ("drift-kick body under Forest-Ruth with a sextupole k2 5", SBendSpec(L=1.0, angle=0.1, k2=5.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
        # (R2-5) the dipole alone beyond 0.07 rad per body step (|h| times the Forest-Ruth drift _FR_D1 hstep, at nst
        # 3: angle = 3 turn / _FR_D1), and the measured grid's worst (k1 3, nst 6, at 1.2 rad per pass)
        ("drift-kick pure dipole under Forest-Ruth beyond the 0.07 rad per body step edge",
         SBendSpec(L=1.0, angle=0.07 * (1 + 1.0e-5) * 3 / max(abs(_FR_D1), abs(_FR_D2)), nst=3, integrator_order=4,
                   bend_model=:drift_kick)),
        ("drift-kick body under Forest-Ruth, k1 0.3, nst 3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, bend_model=:drift_kick)),
        ("drift-kick body under Forest-Ruth, k1 3, nst 6, at the 1.2 rad per pass edge (the grid's worst)",
         SBendSpec(L=1.0, h=edge_in(1.2), b0=edge_in(1.2), k1=3.0, nst=6, integrator_order=4, bend_model=:drift_kick)),
        ("drift-kick pure dipole under Forest-Ruth, 0.6 rad per step, at the 1.2 rad per pass edge",
         SBendSpec(L=1.0, h=edge_in(1.2), b0=edge_in(1.2), nst=2, integrator_order=4, bend_model=:drift_kick)),
        ("drift-kick pure dipole under Forest-Ruth, beyond the 1.2 rad per pass edge",
         SBendSpec(L=1.0, h=1.2 * (1 + 1.0e-6), b0=1.2 * (1 + 1.0e-6), nst=2, integrator_order=4,
                   bend_model=:drift_kick)),
        # q = |k1 + h K0| |h| hstep^3 at angle 0.3 in one step: k1 = q / 0.3 - 0.09, just beyond 0.25 rad per step
        ("drift-kick body under Forest-Ruth, its design term beyond the 0.25 rad per step edge",
         SBendSpec(L=1.0, angle=0.3, k1=0.25 * (1 + 1.0e-5) / 0.3 - 0.09, nst=1, integrator_order=4, bend_model=:drift_kick)),
        # |k1 + h K0| hstep^2 at angle 0.03 in one step: k1 = focusing - 0.0009, just beyond 1
        ("drift-kick body under Forest-Ruth, its step focusing beyond the edge 1",
         SBendSpec(L=1.0, angle=0.03, k1=1.0 * (1 + 1.0e-5) - 0.0009, nst=1, integrator_order=4, bend_model=:drift_kick)),
        # Plan step 9d fix unit FX1 (the second review pass's leads R2-1 and R2-4): the order-2 drift-kick body, R2-1's
        # instance, its kick dipole just beyond 0.001 h off the frame's curvature (under Forest-Ruth, k1 1, h 0.1),
        # beyond 1 rad per pass, the dipole alone beyond 0.05 rad per body step, and a defocusing gradient just beyond
        # the survival check's threshold at 3 turns (`survival_edge_k1`, bisected on `_lattice_survives` in the row's
        # precision: the instance's turns are those it survives, `_rounding_survival_turns`)
        ("drift-kick body at order 2, k1 1.0, nst 6, 0.3 rad per pass (R2-1)", SBendSpec(L=1.0, angle=0.3, k1=1.0, nst=6, bend_model=:drift_kick)),
        ("drift-kick body under Forest-Ruth, k1 1, its kick dipole beyond the 0.001 h mismatch edge",
         MultipoleSpec(L=1.0, h=0.1, kn=(0.1 * (1 - 0.001 * (1 + 1.0e-3)), 1.0), nst=3, integrator_order=4)),
        ("drift-kick body at order 2, k1 0.3, nst 4, beyond the 1 rad per pass edge",
         SBendSpec(L=1.0, h=1.0 * (1 + 1.0e-6), b0=1.0 * (1 + 1.0e-6), k1=0.3, nst=4,
                   bend_model=:drift_kick)),
        # the dipole alone at order 2 turns |h| hstep / 2 per body step: at nst 3, angle = 6 turn
        ("drift-kick pure dipole at order 2 beyond the 0.05 rad per body step edge",
         SBendSpec(L=1.0, angle=0.05 * (1 + 1.0e-5) * 6, nst=3, bend_model=:drift_kick)),
        # (a function: the bisection runs only where the row is built)
        ("drift-kick body at order 2, just beyond the survival threshold at 3 turns",
         () -> SBendSpec(L=1.0, angle=0.3, k1=survival_edge_k1(), nst=4, bend_model=:drift_kick)),
        ("solenoid kn", SolenoidSpec(L=0.8, ks=0.3, kn=(0.0, 0.2), nst=2)),
        ("solenoid kn, 1.1 rad per body step", SolenoidSpec(L=0.8, ks=11.0, kn=(0.0, 0.2), nst=2)),
        ("solenoid at the 3.14 rad per step edge", SolenoidSpec(L=2.0, ks=edge_in(3.14))),
        ("solenoid beyond the 3.14 rad per step edge", SolenoidSpec(L=2.0, ks=3.14 * (1 + 1.0e-6))),
        # on each side of the solenoid's declared band, from `_DECLARED_SOLENOID_PI_BELOW` below pi per step to
        # `_DECLARED_SOLENOID_PI_ABOVE` above it (unit F2 of the batch's third session, review lead RV-4; the edges moved
        # by unit S of the fourth session, leads RV3-13 and RV3-14: a row just inside each edge, the band's largest
        # readings on 0.1 m magnets, and the magnet with a quadrupole at nst 1 the cause holds again)
        ("solenoid 3.0 rad per body step (under the pi band)", SolenoidSpec(L=2.0, ks=3.0)),
        ("solenoid 3.35 rad per body step (beyond the pi band)", SolenoidSpec(L=2.0, ks=3.35)),
        ("solenoid L 0.3 at 3.02 rad per step (just inside the band's lower edge)", SolenoidSpec(L=0.3, ks=2 * 3.02 / 0.3)),
        ("solenoid L 0.8 at 3.30 rad per step (just inside the band's upper edge)", SolenoidSpec(L=0.8, ks=2 * 3.30 / 0.8)),
        ("solenoid L 0.1 at pi per step (the band's largest reading)", SolenoidSpec(L=0.1, ks=2 * 3.1416 / 0.1)),
        ("solenoid with a quadrupole at nst 1, L 0.1, at pi per body step", SolenoidSpec(L=0.1, ks=2 * 3.1416 / 0.05, kn=(0.0, 0.2), nst=1)),
        ("solenoid with a quadrupole at nst 1, 3.14 rad per body step (RV3-13)", SolenoidSpec(L=0.8, ks=15.7, kn=(0.0, 0.2), nst=1)),
        # thin kicks and cavities
        ("thin skew+normal quad", ThinQuadrupoleSpec(k1l=0.05, k1sl=0.02)),
        ("rf thick", ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV, phase=0.3, L=0.5)),
        # a lone cavity in a task is surveyed by its own length (R1-2); the BARE kernels, reachable through `track!`
        # on a compiled op, are their own rows
        ("rf zero voltage, thin", ThinRFCavitySpec(400.8e6; voltage=0.0, e0=275.0e9, mc2=PMASS_EV)),
        ("rf zero voltage, thick", ThinRFCavitySpec(400.8e6; voltage=0.0, e0=275.0e9, mc2=PMASS_EV, L=0.5)),
        _cross_backend_runtime_rows(P, 100.0)...,
        ("rf modulated", ThinRFCavitySpec(197.0e6; gamma0=reference_gamma(51.1e6, 0.511e6),
                    phase=TurnValue(T[0.02 * cos(2pi * k / 5) for k in 1:16]; name="regime_rf_phase"),
                    strength=1.0e-4 * (1 + WhiteNoise(5.0e-3; rng_id=stream("rf modulated"),lane=2)))),
        ("crab modulated", ThinCrabCavitySpec{2}(197.0e6; strengthX=(1.0e-5, -2.0e-6), strengthY=(3.0e-6, 0.0),
                    phase=(WhiteNoise(2.0e-3; rng_id=stream("crab modulated")), 0.2))),
        ("thin crab beyond the harmonic edge", ThinCrabCavitySpec(; frequency=1.0e8, strengthX=ntuple(i -> 1.0 / i, 8 + 1))),
        ("thin crab beyond the strength edge", ThinCrabCavitySpec(; frequency=1.0e8, strengthX=(100.0 * (1 + 1.0e-6), 0.0))),
        ("accelerating cavity thick", ThinAcceleratingCavitySpec(1.3e9; voltage=25.0e6, e0=1.0e9, mc2=EMASS_EV, L=0.5)),
        ("accelerating cavity zero voltage, thin", ThinAcceleratingCavitySpec(1.3e9; voltage=0.0, e0=1.0e9, mc2=EMASS_EV)),
        ("accelerating cavity zero voltage, thick", ThinAcceleratingCavitySpec(1.3e9; voltage=0.0, e0=1.0e9, mc2=EMASS_EV, L=0.5)),
        ("corrector zero length", CorrectorSpec(L=0.0, hkick=0.002, vkick=-0.001)),
        ("ptc cavity zero length", RFCavitySpec(L=0.0, frequency=197.0e6, strength=0.003, phase=0.2, gamma0=3.2)),
        ("ptc crab cavity zero length", CrabCavitySpec(L=0.0, frequency=197.0e6, strengthX=0.002, strengthY=-0.001, gamma0=3.2)),
        # radiation: excitation, the maps, the identity
        ("radiation exciting", LumpedRadSpec(damping_turns=(1000.0, 1000.0, 500.0), emit=(1.0e-4, 8.0e-5, 1.0e-2) .^ 2,
                                             rng_id=stream("radiation exciting"))),
        ("radiation exciting in maps", LumpedRadSpec(; damping_turns=(10.0, 20.0, 30.0), emit=(1.0e-4, 8.0e-5, 1.0e-2) .^ 2, maps...,
                                                     rng_id=stream("radiation exciting in maps"))),
        ("radiation damping in maps", LumpedRadSpec(; damping_turns=(10.0, 20.0, 30.0), is_excitation=false, maps...,
                                                    rng_id=stream("radiation damping in maps"))),
        ("radiation neither", LumpedRadSpec(damping_turns=(1000.0, 1000.0, 500.0), is_damping=false, is_excitation=false,
                                            rng_id=stream("radiation neither"))),
        # strong beams: the virtual drifts, the elliptic beam, beams round at the IP only
        ("strong beam chromatic", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), virtual_drift=ChromaticDrift()))),
        ("strong beam chromatic, 3 slices", GaussianStrongBeamSpec(; thin=_thin_strong_beam_spec(; kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), virtual_drift=ChromaticDrift()),
                                                                ns=3, sigz=7.0e-3, slice_method=:equal_area)),
        ("strong beam elliptic chromatic", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6),
                                                 virtual_drift=ChromaticDrift()))),
        ("strong beam exact", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-4, beta=(1.0, 1.0), sigma=(1.0e-3, 1.0e-3), virtual_drift=ExactHamiltonianDrift()))),
        ("strong beam elliptic", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6)))),
        ("strong beam elliptic exact", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6),
                                                 virtual_drift=ExactHamiltonianDrift()))),
        ("strong beam round at IP, alpha (F-118)", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0), alpha=(0.5, 0.0), sigma=(1.0e-4, 1.0e-4)))),
        ("strong beam round at IP, beta (F-118)", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 0.1), sigma=(1.0e-4, 1.0e-4)))),
        ("strong beam round at IP, x-py (F-118)", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, covariance=coupled))),
        # nearly round beams (plan step 7; the owner's answer of 2026-12-07 to plan step 6's question 7): the kernel's
        # roundness eta on each side of 0.01, the series blend, the drifts
        ("strong beam near round, eta 0.002", near_round(0.002)),
        ("strong beam near round at the 0.01 eta edge", near_round(0.01 * (1 - 1.0e-9))),
        ("strong beam near round beyond the 0.01 eta edge", near_round(0.01 * (1 + 1.0e-6))),
        ("strong beam near round, eta 0.001", near_round(0.001)),
        ("strong beam near round, eta 5e-4", near_round(5.0e-4)),
        # the Float64 switch's blend [1.31e-4, 2.62e-4] since its factor went from 64 to 8 (unit W of the batch's fourth
        # session, 2026-12-13; until then [2.21e-4, 4.41e-4], and this row was eta 3e-4): eta 2e-4 inside it, eta 3e-4
        # on the elliptic side at the switch, where w is evaluated at |z| up to about 37 (Johnson's continued fraction)
        ("strong beam near round, eta 2e-4 (the series blend)", near_round(2.0e-4)),
        ("strong beam near round, eta 3e-4 (the elliptic side at the switch)", near_round(3.0e-4)),
        # a nearly round beam whose particles reach its tails (the third session's review lead RV2-1): sigma 100/6 um,
        # so the reader's beam reaches 6 to 7.6 sigma and hands w |z| up to about 120, the continued fraction's zone
        # 20 <= |z| < 160 where Johnson's fitted count was one level short (unit W, 2026-12-13). A coverage row, not the
        # zone's guard: declared (eta below 0.2, bound 1024 on px, py), it read 23.52 ulps on the old count and 8.41 on the new, so
        # a w far worse in the zone stays green here (review lead RV3-7); the zone is guarded by the Faddeeva testset's
        # points of block (2b) in test/suite/elements_tracking.jl (red on the old count, 22.6 eps at (46.3, 44.7))
        ("strong beam near round, eta 0.001, narrow (the reader's beam to 6 sigma, w's continued fraction zone)",
         near_round(0.001; sigma=100.0e-6 / 6)),
        # a wide strong beam (unit F7's finding 2; unit W, 2026-12-13, review leads RV3-1, RV3-15, RV3-16): 1 mm, kbb
        # 1e-4, the reader's beam within 0.13 of its sigma, its kick setting the momenta's scale, where the
        # Bassetti-Erskine difference exceeds the kick by about 2 / (R sqrt(eta)) and amplifies the Float64 w's rounding.
        # At eta 0.01 the original wide-core witness (B by X on x, y and pz, 1.19 / 1.94 / 1.56 of
        # C_A max(envX, 1) at 400 particles, py 398.2 ulps, on the w with the Maclaurin series near the origin; 2382 on
        # py with Weideman's form there); beyond the near-round range (eta 0.5) A since the series, 0.67 at 2000 particles
        # (4.36 with Weideman's form): a guard of w near the origin, its headroom 1.5 (at eta 0.3 it read 0.956, the
        # correctly rounded w's own reading, 4% headroom)
        ("strong beam wide (1 mm, kbb 1e-4) near round at eta 0.01, the reader's beam in its core",
         near_round(0.01; sigma=1.0e-3, kbb=1.0e-4)),
        ("strong beam wide (1 mm, kbb 1e-4) at eta 0.5, beyond the near-round range",
         near_round(0.5; sigma=1.0e-3, kbb=1.0e-4)),
        ("strong beam near round, eta 0.002, exact drift", near_round(0.002; virtual_drift=ExactHamiltonianDrift())),
        ("strong beam near round, eta 0.002, chromatic drift", near_round(0.002; virtual_drift=ChromaticDrift())),
        ("strong beam round at IP, 3 slices (F-118)",
         GaussianStrongBeamSpec(; thin=_thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0), alpha=(0.5, 0.0), sigma=(1.0e-4, 1.0e-4)),
                                ns=3, sigz=7.0e-3, slice_method=:equal_area)),
        # linear maps
        ("chromaticity kick with zeta", ChromaticityKickSpec(xi=(1.2, -0.8), beta=(0.82, 0.075), alpha=(0.01, -0.02),
                                                             zeta=(0.002, -0.001, 0.0, 0.0), eta=(0.001, 0.0, -0.001, 0.0),
                                                             R=(0.001, -0.0005, 0.0003, 0.0007))),
        ("linear6d z-pz row", Linear6DSpec(matrix=zpz_map)),
        ("linear6d particle tunes", Linear6DSpec(; beta1=(0.82, 0.075, 91.0), beta2=(0.8, 0.072, 90.0), alpha1=(0.01, -0.02, 0.0),
                                                 alpha2=(0.0, 0.0, 0.0), dmu=(0.08, 0.12, 0.02),
                                                 particle_tunes=(nux=0.0127, nuz=-0.0031))),
        ("crab dispersion zero", CrabDispersionSpec(zeta1=0.0)),
        ("momentum dispersion zero", MomentumDispersionSpec(eta1=0.0)),
        ("patch", PatchSpec(dx=1.0e-5, dz=2.0e-5, angle_x=1.0e-4, angle_s=0.01)),
        ("patch beyond the angle edge", PatchSpec(angle_y=0.1 * (1 + 1.0e-6))),
        ("patch beyond the offset edge", PatchSpec(dz=1.0 * (1 + 1.0e-6))),
        # on each side of the patch's declared edge, its offset turned by its angles above `_DECLARED_PATCH_TURNED_OFFSET`
        # (unit F2 of the batch's third session, review lead RV-4)
        ("patch offset 0.05 m turned by 0.05 rad (beyond the 1 mm edge)", PatchSpec(dz=0.05, angle_x=0.05, angle_y=-0.03, angle_s=0.05)),
        ("patch offset 0.01 m turned by 0.05 rad (under the 1 mm edge)", PatchSpec(dz=0.01, angle_x=0.05, angle_y=-0.03, angle_s=0.05)),
        ("xy coupling beyond the edge", XYCouplingSpec(r1=0.5 * (1 + 1.0e-6))),
        # the half crossing angle up to 0.05 rad and beyond (plan step 7, the owner's answer of 2026-12-07;
        # SuperKEKB's 41.5 mrad)
        ("lorentz boost beyond the 0.03 rad edge", LorentzBoostSpec(0.03 * (1 + 1.0e-6))),
        ("lorentz boost at 41.5 mrad (SuperKEKB)", LorentzBoostSpec(0.0415)),
        ("lorentz boost beyond the 0.05 rad edge", LorentzBoostSpec(0.05 * (1 + 1.0e-6))),
        ("inverse lorentz boost beyond the 0.03 rad edge", RevLorentzBoostSpec(0.03 * (1 + 1.0e-6))),
        ("inverse lorentz boost at 41.5 mrad (SuperKEKB)", RevLorentzBoostSpec(0.0415)),
        ("inverse lorentz boost beyond the 0.05 rad edge", RevLorentzBoostSpec(0.05 * (1 + 1.0e-6))),
        # the frame wrappers and lines: a misaligned quadrupole, whose map moves every transverse coordinate, so the
        # frame change runs and the untouched check has no coordinate to hold (a misaligned marker compiles to the
        # identity it is, unit U5; these rows were markers until the rounding simplification batch's third session, unit
        # F2, review lead RV-8; a zero-zeta crab dispersion, U5's suggestion, leaves x untouched in exact arithmetic, and
        # its frame's one-ulp residue there reads red in the untouched check, `F2/out/scan_*`): an offset, a z offset, a
        # small pitch, on each side of 1 mrad and at the pitched frame's upper edge (`_DECLARED_PITCH_MAX`: the frame's
        # pitch SINE, `_frame_pitch_sine`, read in T; beyond the upper edge the magnet reads B,
        # `_rounding_declaration_beyond_rows`), a roll
        ("quadrupole x_offset 0.1 mm", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, x_offset=1.0e-4)),
        ("quadrupole z_offset 1 mm", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, z_offset=1.0e-3)),
        ("quadrupole x_pitch 0.05 mrad", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, x_pitch=5.0e-5)),
        ("quadrupole x_pitch 1 mrad", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, x_pitch=1.0e-3)),
        ("quadrupole y_pitch at the 1 mrad edge", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, y_pitch=edge_in(1.0e-3))),
        ("quadrupole y_pitch beyond the 1 mrad edge", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, y_pitch=1.0e-3 * (1 + 1.0e-6))),
        ("quadrupole y_pitch at the 10 mrad edge", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, y_pitch=edge_in(_DECLARED_PITCH_MAX))),
        ("quadrupole roll 1.5", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, tilt=1.5)),
        ("marker ref_tilt", MarkerSpec(ref_tilt=0.01)),
        ("marker ref_tilt 3.0", MarkerSpec(ref_tilt=3.0)),
        ("marker ref_tilt -2.0", MarkerSpec(ref_tilt=-2.0)),
        # lines of several rounding members (fix unit FXB, the review's lead R1-1): judged as lines, by their own runs
        ("line misaligned", BeamLine("G", DriftSpec(L=0.5), QuadrupoleSpec(L=0.4, k1=1.7, nst=2); x_offset=1.0e-4)),
        ("line of two zero-zeta crab dispersions", BeamLine("M", CrabDispersionSpec(zeta1=0.0), CrabDispersionSpec(zeta1=0.0))),
        # the cells validation/lattice_cells.jl and the suite judge (`_lattice_cell_specs`)
        ("lattice cell FODO", _lattice_cell_specs(:fodo)),
        ("lattice cell FODO+sext", _lattice_cell_specs(:fodo; sextupole=true)),
        ("lattice cell DBA", _lattice_cell_specs(:dba)),
        ("lattice cell DBA+sext", _lattice_cell_specs(:dba; sextupole=true)),
        ("lattice cell TBA", _lattice_cell_specs(:tba)),
        ("lattice cell TBA+sext", _lattice_cell_specs(:tba; sextupole=true)),
        # the lines test/suite/cuda.jl's CPU/CUDA readers judge (`_cross_backend_strong_beam_line`: the wrapped-beam
        # table's two sub-lines, the two-beam attribution) and the backend-consistency script's composed line, judged
        # at 2 turns (its beam's, the census's)
        ("a round strong beam between drifts (cuda.jl sub-line)", _cross_backend_strong_beam_line(:round_between_drifts)),
        ("an elliptic strong beam between drifts, misaligned (cuda.jl sub-line)",
         _cross_backend_strong_beam_line(:elliptic_between_drifts)),
        ("two strong beams in one misaligned line (cuda.jl attribution)", _cross_backend_strong_beam_line(:two_beams)),
        ("the backend-consistency script's composed line", _cross_backend_composed_line(T), 2),
        # the review's counterexample (R1-1): a thin lens imaging x onto px, then a 1 cm drift (x 512 ulps of its
        # turn-end scale against a summed 24 of its members)
        ("thin lens k1l 100 then a 1 cm drift (R1-1)", (ThinQuadrupoleSpec(k1l=100.0, k1sl=0.1), DriftSpec(L=0.01))),
        # the review's R1-7: a rounding lens (k1l = -100 with a skew part) and an exact one (+100) bringing px back to
        # its scale
        ("thin lens -100 with skew, then an exact +100 lens (R1-7)", (ThinQuadrupoleSpec(k1l=-100.0, k1sl=0.1),
                                                                      ThinQuadrupoleSpec(k1l=100.0))),
        # the transverse translation (fix unit FXE, the review's lead R1-8): the magnets whose field leaves the
        # displaced coordinate nearly unchanged (sextupole, octupole), at 0.1 mm (`_DECLARED_TRANSLATION`, the
        # translation's declaration's guard) and just beyond it
        ("sextupole translated at the 0.0001 m edge", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=edge_in(_DECLARED_TRANSLATION),
                                                                    y_offset=edge_in(_DECLARED_TRANSLATION))),
        ("octupole translated at the 0.0001 m edge", OctupoleSpec(L=0.15, k3=80.0, nst=2, x_offset=edge_in(_DECLARED_TRANSLATION),
                                                                  y_offset=edge_in(_DECLARED_TRANSLATION))),
        ("sextupole translated beyond the 0.0001 m edge", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=_DECLARED_TRANSLATION * (1 + 1.0e-6))),
        # translations up to 1 cm (the coordinator's follow-up of fix unit FXE): R1-8's two counterexamples, every
        # kind the translated rows cover there, a 10 mrad pitch on a 1 m sextupole (a 5 mm pivot shift), and beyond
        ("sextupole at x_offset 1 cm (R1-8)", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=edge_in(1.0e-2))),
        ("octupole at x and y offsets 1 cm (R1-8)", OctupoleSpec(L=0.15, k3=80.0, nst=2, x_offset=edge_in(1.0e-2),
                                                                 y_offset=edge_in(1.0e-2))),
        ("quadrupole with fringes at x and y offsets 1 cm", QuadrupoleSpec(L=0.4, k1=0.8, nst=2, fringe=:all, va=0.03, vs=1.0e-4,
                                                                           x_offset=edge_in(1.0e-2),
                                                                           y_offset=edge_in(1.0e-2))),
        ("multipole at y_offset 1 cm", MultipoleSpec(L=0.3, k1=0.5, k2=4.0, nst=2, y_offset=edge_in(1.0e-2))),
        ("zero-zeta crab dispersion at x_offset 1 cm", CrabDispersionSpec(zeta1=0.0, x_offset=edge_in(1.0e-2))),
        ("elliptic strong beam at x_offset 1 cm", GaussianStrongBeamSpec(; ns=1, x_offset=edge_in(1.0e-2),
            thin=_thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0, beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6)))),
        ("sextupole of 1 m pitched by 10 mrad (a 5 mm pivot shift)", SextupoleSpec(L=1.0, k2=6.0, nst=2, x_pitch=edge_in(_DECLARED_PITCH_MAX))),
        # the pitched frame's worst reading at its upper edge (unit D of the batch's fourth session, `D/out/`): a short
        # sextupole pitched in y, py quantized at ulp(sin pitch), 1024 ulps of py's scale, CPU against CUDA 2830 ulps
        # with envT 0 in Float64 (red under G alone on the base: review lead RV2-12), py 4712 / 6671 ulps from exact
        ("sextupole of 0.25 m pitched by 10 mrad in y (RV2-12)", SextupoleSpec(L=0.25, k2=6.0, nst=2, y_pitch=edge_in(_DECLARED_PITCH_MAX))),
        ("sextupole translated beyond the 0.01 m edge", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=1.0e-2 * (1 + 1.0e-6))),
        # a PITCHED frame carrying an offset (the coordinator's follow-up of fix unit FXE): a 0.5 mrad pitch on a
        # 0.25 m sextupole (6.25e-5 m at its ends), and the same magnet pitched by 1 mrad at 1 cm
        ("pitched sextupole inside the 0.0001 m offset edge", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=5.0e-4)),
        ("pitched sextupole at x_offset 1 cm", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=1.0e-3, x_offset=1.0e-2)),
        # the second review pass's lead RV2-9: instances just outside the edges unit F2 had narrowed the guards to, each
        # B there (`RV2/out/rv2_guard_edges_*`), inside the guards unit F7 restored: a long quadrupole pitched by 0.07 mrad
        # in x and y and a long sextupole by 0.05 mrad (the pitched frame, any pitch), a strong octupole at 0.45 mm (the
        # translation, above 0.1 mm), a skew body of k1s 0.025 (any content beyond the dipole and a normal gradient), a
        # strong beam at eta 0.085 (below 0.2); a 2 m body of 18 steps just under the Float32 many-steps edge 20, A in
        # both precisions (unit F7's scan, 0.79 in Float32)
        ("quadrupole of 3 m pitched by 0.07 mrad in x and y (RV2-9)", QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=0.7e-4, y_pitch=0.7e-4)),
        ("sextupole of 2 m pitched by 0.05 mrad (RV2-9)", SextupoleSpec(L=2.0, k2=6.0, nst=4, x_pitch=0.5e-4)),
        # unit P of the batch's fourth session (review lead RV3-20): the pitched frame's momenta on each side of a pitch
        # sine of 2^-15. Below it a 3 m quadrupole pitched 0.02 mrad in x and y reads x, px and py within X: the momenta's
        # outside row; above it the same magnet pitched 1 mrad. Both were the witnesses of the faces' offset cause too (z
        # 181 ulps below, 593 / 458 above, Float64 / Float32, on 7fa7721f), removed by unit F of the faces' offset session
        # (2026-12-13), which formed that offset from small quantities: z reads within X on both since (`F/out/`)
        ("quadrupole of 3 m pitched by 0.02 mrad in x and y (RV3-20)", QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=2.0e-5, y_pitch=2.0e-5)),
        ("quadrupole of 3 m pitched by 1 mrad in x and y (RV3-20)", QuadrupoleSpec(L=3.0, k1=0.5, nst=8, x_pitch=1.0e-3, y_pitch=1.0e-3)),
        ("octupole of 0.5 m, k3 300, at x and y offsets 0.45 mm (RV2-9)", OctupoleSpec(L=0.5, k3=300.0, nst=4, x_offset=0.45e-3, y_offset=0.45e-3)),
        ("drift-kick body under Forest-Ruth with a skew gradient k1s 0.025 (RV2-9)",
         SBendSpec(L=1.0, angle=0.3, k1s=0.025, nst=3, integrator_order=4, bend_model=:drift_kick)),
        ("strong beam near round, eta 0.085 (RV2-9)", near_round(0.085)),
        ("drift-kick body of 2 m, 0.4 rad, k1 0.5, 18 steps under Forest-Ruth (under the Float32 many-steps edge)",
         SBendSpec(L=2.0, angle=0.4, k1=0.5, nst=18, integrator_order=4, bend_model=:drift_kick)),
        # unit D of the batch's fourth session: (F7's finding 1) a strong translated quadrupole whose displaced beam
        # dies at its second turn (400 -> 102 particles on the reader's CPU arm, |y| to 0.55 m: the fourth session's
        # reviewer), which the bare magnet's survival check did not see (0.166 at 2 turns): its turns are read through the
        # misalignment now (`_rounding_magnets`, `_lattice_survives(::MisalignedElement, turns)`), 1, where the base read
        # 2 and its CPU arm's losses red; its y 20870 / 5351 ulps from exact at 2000 particles beyond the translation's
        # 4096 were that blow-up (envX near 400), at its second turn; (RV2-10) an `:exact` body of 48 steps surviving 2
        # turns, declared by the many steps at the 2 turns it is read (the declaration's survival gate read 3 turns on
        # the base, where its x read 79.6 ulps against C_A 64 at 2000 particles, undeclared and red; 0.85 to 0.95 of
        # C_A max(envX, 1) at the suite's 400)
        ("quadrupole of 2.5 m, k1 2.5, order 4, at x and y offsets 0.45 mm (F7)",
         QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4, x_offset=0.45e-3, y_offset=0.45e-3)),
        ("exact sbend of 3 m, 0.3 rad, k1 1, 48 steps, order 4, surviving 2 turns (RV2-10)",
         SBendSpec(L=3.0, angle=0.3, k1=1.0, nst=48, integrator_order=4)),
        # the translation's B on px (unit D's scan on the instances whose beam survives as tracked): a 2 m quadrupole of
        # k1 2.5 offset 0.45 mm, alive at its 2 turns, px 2.18 / 2.0 of C_A max(envX, 1) at 400 particles (Float64 /
        # Float32), undeclared and red on the base, whose translation named x and y only
        ("quadrupole of 2 m, k1 2.5, order 4, at x and y offsets 0.45 mm (the translation's px)",
         QuadrupoleSpec(L=2.0, k1=2.5, nst=8, integrator_order=4, x_offset=0.45e-3, y_offset=0.45e-3)),
        ("aperture killing", ApertureSpec(shape=:ellipse, x_limit=7.0e-5, y_limit=5.6e-5)),
    ]
    for r in rows
        keep(r[1]) || continue
        spec = r[2] isa Function ? r[2]() : r[2]
        el = spec isa ElementSpec ? P(spec) : spec isa Tuple ? map(P, spec) : spec
        _rounding_add!(out, r[1], el; runtime_label=el isa AbstractTrackOp ? r[1] : nothing, stated=length(r) >= 3 ? r[3] : 3)
    end
    A(label, spec) = keep("added: " * label) ? _rounding_add!(out, "added: " * label, P(spec)) : out
    # the strong long magnets (the note's section 6.2; at 2 passes, the owner's answer 5)
    h = 0.2 / 2.5
    A("strong long magnet dk o4 L2.5 k1 2.5 nst8", MultipoleSpec(L=2.5, h=h, kn=(h, 2.5), nst=8, integrator_order=4))
    A("strong long magnet dk o2 L2.5 k1 2.5 nst8", MultipoleSpec(L=2.5, h=h, kn=(h, 2.5), nst=8, integrator_order=2))
    A("strong long magnet exact twin o4 L2.5 a0.2 k1 2.5 nst8", SBendSpec(L=2.5, angle=0.2, k1=2.5, nst=8, integrator_order=4, bend_fringe=false))
    A("strong long magnet straight quadrupole o4 L2.5 k1 2.5 nst8", QuadrupoleSpec(L=2.5, k1=2.5, nst=8, integrator_order=4))
    # the faces' twins with b0 and kn[1] (the note's section 8; unit UF)
    for (lab, kw) in (("faces 0.05, bend_fringe off", (bend_fringe=false, e1=0.05, e2=0.05)),
                      ("faces 0.05/-0.03 + bend fringe + fint/hgap", (e1=0.05, e2=-0.03, fint1=0.5, fint2=0.4, hgap1=0.02, hgap2=0.025)))
        for model in (:exact, :drift_kick)
            A("faces twin $(model): h 0.1 b0 0.08 kn1 0.02 nst 64 o4, $(lab)",
              SBendSpec(; L=1.0, h=0.1, b0=0.08, kn=(0.02,), nst=64, integrator_order=4, bend_model=model, kw...))
        end
    end
    A("faces twin (b): multipole h 0.1 b0 0 kn (0.1, 0.2) nst 4 faces 0.05", MultipoleSpec(L=1.0, h=0.1, b0=0.0, kn=(0.1, 0.2), nst=4, e1=0.05, e2=0.05))
    # the strong beam across eta (the note's section 4.2; reviewer R's beams)
    for eta in (0.005, 0.02, 0.05, 0.07, 0.1, 0.2)
        A("strong beam near round, eta $(eta)", near_round(eta))
    end
    A("strong beam elliptic 60 x 20 um (eta 0.8)", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
        beta=(0.5, 0.2), alpha=(0.0, 0.0), sigma=(60.0e-6, 20.0e-6))))
    A("strong beam flat 200 x 3 um", GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
        beta=(1.0, 0.05), alpha=(0.0, 0.0), sigma=(200.0e-6, 3.0e-6))))
    # the drift-kick dipoles off h and their neighbours (the note's section 6.4)
    A("dk pure dipole o2 angle 0.01 nst 8", SBendSpec(L=1.0, angle=0.01, nst=8, bend_model=:drift_kick))
    A("dk pure dipole o4 angle 0.01 nst 6", SBendSpec(L=1.0, angle=0.01, nst=6, integrator_order=4, bend_model=:drift_kick))
    A("dk pure dipole o2 angle 0.01 nst 8, K0 0.999 h", MultipoleSpec(L=1.0, h=0.01, kn=(0.01 * 0.999,), nst=8))
    A("dk pure dipole o4 angle 0.01 nst 6, K0 1.001 h", MultipoleSpec(L=1.0, h=0.01, kn=(0.01 * 1.001,), nst=6, integrator_order=4))
    A("exact sector bend angle 1.0", SBendSpec(L=1.0, angle=1.0))
    A("exact sector bend angle 1.0 nst 3 order 4", SBendSpec(L=1.0, angle=1.0, nst=3, integrator_order=4))
    # the fingerprint's misaligned bend, and an offset alone and a roll alone (the owner's answer 3)
    A("fingerprint sbend_misaligned", SBendSpec(L=1.0, angle=0.1, nst=2, x_offset=1.0e-4, tilt=0.01))
    A("sbend angle 0.1 nst 2, x_offset 1e-4 only", SBendSpec(L=1.0, angle=0.1, nst=2, x_offset=1.0e-4))
    A("sbend angle 0.1 nst 2, tilt 0.01 only", SBendSpec(L=1.0, angle=0.1, nst=2, tilt=0.01))
    # the misaligned curved element's worst readings on unit D's dense scan of the batch's fourth session (`D/out/`): an
    # offset of 1e-7 on a faced bend (x 2643 ulps from exact in Float64) and of 1e-5 on a long bend with a gradient (px
    # 15200 in Float32, beyond the base's 8192: red there)
    A("sbend L 1.1 angle 0.198 faces 0.1 nst 4, x_offset 1e-7 only", SBendSpec(L=1.1, angle=0.198, e1=0.1, e2=0.1, nst=4, x_offset=1.0e-7))
    A("sbend L 3 angle 0.3 k1 0.2 nst 8 o4, x_offset 1e-5 only", SBendSpec(L=3.0, angle=0.3, k1=0.2, nst=8, integrator_order=4, x_offset=1.0e-5))
    # and its worst readings once the faces' offsets are formed from small quantities (unit F of the faces' offset
    # session, 2026-12-13, `F/out/`): the two rows above fell to 8.8 / 19.3 ulps (Float64, 2000 particles) and 7.4 / 12.5
    # (Float32); what remains is the frames' axes, the curved body's `Ac W Aen` rounded at the bend angle's scale: a
    # curved frame pitched below a pitch sine of 2^-15, where the pitched frame's momenta are not declared, px 2039 /
    # 3072 ulps on a 1 m bend pitched 1e-8 in x and 5871 / 18.4 on a 3 m bend pitched 2e-5 in y (Float64 / Float32, 400
    # particles)
    A("sbend L 1 angle 0.1 nst 4, x_pitch 1e-8", SBendSpec(L=1.0, angle=0.1, nst=4, x_pitch=1.0e-8))
    A("sbend L 3 angle 0.3 k1 0.2 nst 8 o4, y_pitch 2e-5", SBendSpec(L=3.0, angle=0.3, k1=0.2, nst=8, integrator_order=4, y_pitch=2.0e-5))
    # the pitched curved frame's px (review lead RV4-10): the same bend pitched 2 mrad, px 10880 / 10460 ulps (Float64 /
    # Float32, 400 particles), beyond a quarter of the merged 32768: its own cause's witness and its bound's row
    A("sbend L 3 angle 0.3 k1 0.2 nst 8 o4, y_pitch 2e-3", SBendSpec(L=3.0, angle=0.3, k1=0.2, nst=8, integrator_order=4, y_pitch=2.0e-3))
    # a misaligned beam line holding bends (review lead RV4-4 of the faces' offset session): its composed axes round as a
    # curved body's, x and px 47 of C_A max(envX, 1) in Float64 with an offset alone (RV4's reading), undeclared before
    # (Float32 red; Float64 read only through the faces' offset's z-only cause). The wrapper alone declares,
    # so the curved bound covers its coordinates while the remaining coordinates retain X (RV4-9).
    A("girder of two bends, 3 m, x_offset 1e-4 (RV4-4)", BeamLine("G", SBendSpec(L=1.0, angle=0.05, nst=4), DriftSpec(L=0.5),
                                                                   SBendSpec(L=1.5, angle=0.1, nst=4); x_offset=1.0e-4))
    # bodies of many steps (the owner's answer 3), and on each side of the declaration's edges at order 4 (32 steps in
    # Float64, 20 in Float32; units F2 and F7 of the batch's third session, review leads RV-4 and RV2-9: nst 56 the step
    # count RV2 read B at, 1.80 of C_A max(envX, 1), between F2's scan points 48 and 64)
    for (order, nst) in ((2, 32), (2, 64), (4, 16), (4, 24), (4, 32), (4, 48), (4, 56), (4, 64))
        A("dk body h 0.1 K0 h nst $(nst) o$(order)", SBendSpec(L=1.0, angle=0.1, nst=nst, integrator_order=order, bend_model=:drift_kick))
    end
    # the pitched frame's and the translation's onsets (the owner's answer 3; on magnets: a misaligned marker is the identity)
    for p in (1.0e-4, 2.0e-4)
        A("sextupole x_pitch $(p)", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=p))
    end
    for dx in (5.0e-4, 1.0e-3, 3.0e-3)
        A("sextupole x_offset $(dx) (the R1-8 sextupole)", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=dx))
        A("octupole x and y offsets $(dx) (the R1-8 octupole)", OctupoleSpec(L=0.15, k3=80.0, nst=2, x_offset=dx, y_offset=dx))
    end
    keep("added: case L, BBSCL ring at 32 cells (321 elements)") &&
        _rounding_add!(out, "added: case L, BBSCL ring at 32 cells (321 elements)", _rounding_case_l(T, 32); arms=:cpu)
    # the rounding triage's backlog
    B(label, spec) = keep("backlog: " * label) ? _rounding_add!(out, "backlog: " * label, spec isa Tuple ? map(P, spec) : P(spec)) : out
    for a in (1.0e-5, 1.0e-7, 1.0e-9)
        B("sbend angle $(a), L 0.5 (z through dphi / b0)", SBendSpec(L=0.5, angle=a))
    end
    B("drift-kick body with faces and fint", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02))
    for a in (0.06, 0.1, 0.3)
        B("lorentz boost $(a)", LorentzBoostSpec(a))
        B("inverse lorentz boost $(a)", RevLorentzBoostSpec(a))
    end
    B("quad pole faces 0.7, every fringe, soft edge", QuadrupoleSpec(L=0.3, k1=1.2, e1=0.7, e2=0.7, fringe=:all, va=0.03, vs=1.0e-4, nst=2))
    B("sbend k1 pole faces 0.7, every fringe, soft edge", SBendSpec(L=1.1, angle=0.05, k1=0.2, e1=0.7, e2=0.7, fringe=:all, va=0.03, vs=1.0e-4, nst=2))
    B("drift, an entry pole face at 0.7", DriftSpec(L=0.5, e1=0.7))
    for (fint, hgap) in ((0.5, 0.02), (0.5, 0.1), (1.0, 0.2))
        B("exact fringe, faces 0.05, FINT*HGAP $(fint * hgap)", SBendSpec(L=1.0, angle=0.1, e1=0.05, e2=0.05, fint1=fint, fint2=fint, hgap1=hgap, hgap2=hgap))
    end
    B("sbend faces 0.1 with tilt 0.3 (_rot_xz radicand)", SBendSpec(L=1.0, angle=0.1, e1=0.1, e2=0.1, tilt=0.3))
    B("quad face 0.1 with tilt 0.3 (_rot_xz radicand)", QuadrupoleSpec(L=0.3, k1=1.2, e1=0.1, tilt=0.3))
    B("patch angles 0.05 with offsets (_patch_map radicand)", PatchSpec(dx=1.0e-4, dy=-5.0e-5, dz=0.2, angle_x=0.05, angle_y=-0.03, angle_s=0.05))
    B("solenoid | patch | drift (the split residual)", (_example_measurement_point(:solenoid), _example_measurement_point(:patch),
                                                        _example_measurement_point(:drift)))
    B("misaligned quad | ref-tilted faced bend | patch (the mixed context)",
      (QuadrupoleSpec(L=0.3, k1=1.6, nst=2, x_offset=1.0e-4, y_offset=-5.0e-5),
       SBendSpec(L=0.3, angle=0.01, k1=0.05, e1=0.004, e2=0.003, fringe=:all, nst=2, ref_tilt=0.05),
       PatchSpec(dx=1.0e-6, dz=2.0e-6, angle_x=1.0e-5, angle_s=0.01)))
    keep("backlog: case L, BBSCL ring at 8 cells (81 elements)") &&
        _rounding_add!(out, "backlog: case L, BBSCL ring at 8 cells (81 elements)", _rounding_case_l(T, 8); arms=:cpu)
    allunique(r.label for r in out) || throw(ArgumentError("_rounding_instances: a label appears twice"))
    if wanted !== nothing
        unknown = sort!(collect(setdiff(wanted, (r.label for r in out))))
        isempty(unknown) || throw(ArgumentError("_rounding_instances: the set in $(T) holds no row labelled " *
                                                join(repr.(unknown), ", ")))
    end
    moved = _rounding_turns_moved(out)
    stale = wanted === nothing ? _rounding_turns_stale(out) : String[]
    for m in moved   # a moved row stays, at its pinned turns or the fewer it now survives
        i = findfirst(r -> r.label == m.label, out)
        out[i] = merge(out[i], (turns=min(m.pinned, m.derived),))
    end
    return (rows=out, moved=moved, stale=stale)
end

"""
    _rounding_declaration_beyond_rows(T) -> Vector{NamedTuple}

The rows beyond a declared class's range that read B by design, in `T`, as
`_rounding_instances` builds a row (`(label, element, turns, arms, runtime_label,
aperture)`), each a documented limit no declaration covers and X reads red (category B):
- a magnet pitched just beyond the pitched frame's upper edge (`_DECLARED_PITCH_MAX`, the
  frame's pitch sine, read in T), short enough that its ends move less than the translation's
  0.1 mm edge: a 1 cm quadrupole, py 2573 / 3021 ulps of its scale from exact (Float64 /
  Float32, up to 3 turns, 400 particles; unit F of the faces' offset session, `F/out/`). The
  0.4 m quadrupole and the 1 m sextupole that were these rows (unit F2 of the rounding
  simplification batch's third session, `F2/out/beyond_*`) read B on z, the faces' offset,
  not on their momenta: their ends move 2 and 5 mm, so the translation's bound holds their
  px and py (761 / 578 and 1164 / 1126 ulps against 4096), and with the faces' offset formed
  from small quantities they read within their declarations; beyond 10 mrad the momenta's
  quantum still grows past the translation's bound (a 0.25 m sextupole pitched 50 mrad, py
  2.55e4 / 2.10e4 ulps against 4096 max(envX, 1): red by its declared class, not undeclared);
- a body with kicks at a quarter turn per body step, outside the quarter turn's declaration
  (unit F2's finding 1, `SBendSpec(L=1.0, h=6.282, b0=6.282, k1=0.1, nst=2)`, 1.5705 rad per
  step: px 1.87e5 / 2.29e5 ulps from exact, Float64 / Float32, 400 particles; documented by
  unit D of the fourth session, `_DECLARED_QUARTER_TURN`'s note);
- a solenoid with multipole content beyond nst 1 inside the solenoid declaration's pi band
  (F2's magnet at 3.14 rad per body step), a documented limit: its Strang loop's roundings
  grow with nst (unit S of the fourth session, `_declared_class(::Solenoid)`'s note);
- a plain solenoid at pi per step stronger than the band's declared |ks| <= 140 per m (0.03 m,
  |ks| 209: 4103 ulps of px's scale, Float64, 2000 particles), a documented limit (the same
  note; the third review pass's lead RV3-17).
Not rows of the set, whose every row reads green: the declarations' testsets read each by
name, its declaration absent and X naming its B, so the range's edge is where X takes over,
seen to fire (review lead RV-8; the B beyond each range is carried by the declaration's row,
"Moderate cancellations the rounding triage found").
"""
function _rounding_declaration_beyond_rows(::Type{T}) where {T<:Union{Float32,Float64}}
    P(s) = _cross_backend_in_precision(s, T)
    beyond = asin(_DECLARED_PITCH_MAX) * (1 + 1.0e-4)    # a pitch sine beyond the edge in either precision
    out = NamedTuple{(:label, :element, :turns, :arms, :runtime_label, :aperture)}[]
    for (label, spec) in (("quadrupole of 1 cm y_pitch beyond the 10 mrad edge", QuadrupoleSpec(L=0.01, k1=0.8, nst=1, y_pitch=beyond)),
                          ("stepped body with a gradient at a quarter turn per body step (F2)",
                           SBendSpec(L=1.0, h=6.282, b0=6.282, k1=0.1, nst=2)),
                          # the solenoid's declaration bounds the plain solenoid alone (`_declared_class(::Solenoid)`): a
                          # solenoid with multipole content is a documented limit, here F2's magnet at 3.14 rad per body
                          # step (`_solenoid_step_angle`, the half step L / (2 nst)), inside the pi band (RV2's reading:
                          # px 1228 / 1426 ulps against the band's 1024; unit S of the batch's fourth session)
                          ("solenoid with a quadrupole at 3.14 rad per body step (a documented limit, undeclared)",
                           SolenoidSpec(L=0.8, ks=31.4, kn=(0.0, 0.2), nst=2)),
                          # and a plain solenoid at pi per step stronger than the declared |ks| <= 140 per m (4103 ulps of
                          # px's scale at 0.03 m, Float64, 2000 particles: the reading grows with |ks|; unit S, lead RV3-17)
                          ("solenoid L 0.03 at pi per step (|ks| 209, beyond the declared 140 per m: a documented limit)",
                           SolenoidSpec(L=0.03, ks=2 * 3.1416 / 0.03)))
        _rounding_add!(out, label, P(spec))
    end
    return out
end
