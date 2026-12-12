# The rounding reader: one judgement of an instance's rounding, CPU against CUDA (G), each
# arm against its 256-bit reference (X), the coordinates the exact map leaves untouched, and
# the declared classes (docs/design/rounding_simplification.md, sections 1, 2, 4.1 and 5; the
# rounding policy, docs/design/rounding_policy.md, as adopted 2026-12-08 with the owner's
# answers of 2026-12-11). Built beside the per-kind classes (`CrossBackendRounding`), which the
# batch's next unit removes (the note's section 4.3).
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
member. The triage's `perturbed` (validation/rounding_triage.jl), the one function every
reader's envelopes use: envT tracks the members on the CPU in T, envX in 256 bits.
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

# The ops a declared member may sit in: the top-level ops and, inside a wrapper of a line, its members.
function _rounding_declared_members(ops, ::Type{T}) where {T}
    found = Tuple{Any,DeclaredClass}[]
    for op in ops
        _rounding_declared_walk!(found, op, T)
    end
    return found
end
function _rounding_declared_walk!(found, op, ::Type{T}) where {T}
    d = _declared_class(op)
    d !== nothing && _declared_in(d, T) && push!(found, (op, d))
    inner = op isa Union{MisalignedElement,RefTilted,TurnModulated} ? getfield(op, :inner) : nothing
    if inner isa CompositeLine
        for m in _element_boundary_plan(inner)
            _rounding_declared_walk!(found, m, T)
        end
    end
    return found
end

# ---------------------------------------------------------------------------
# The runs
# ---------------------------------------------------------------------------

"""
    _rounding_series(element, policy, rep, turns; rng) -> Dict{Int,Phase6DRep}

The reader's protocol (the triage's T4 series): one turn at a time on one task (`track!`
for a runtime op), a host snapshot after each turn 1..`turns`; a task-managed kind (a
phase-space reset) by the class protocol's single run (`_cross_backend_track!`, mutate and
restore), its snapshot at `turns` only. The global RNG at `rng` before the run.
"""
function _rounding_series(el, policy, rep, turns::Integer; rng=_cross_backend_point_rng())
    r = policy isa CUDAExecutionPolicy ? _contract_rep_for_backend(rep, CUDABackend) : _rounding_host(rep)
    set_global_rng!(seed=rng.seed, method=rng.method)
    snaps = Dict{Int,Any}()
    if _rounding_task_managed(el)
        _cross_backend_track!(r, el, policy, turns)
        snaps[turns] = _rounding_host(r)
        return snaps
    end
    step! = if el isa AbstractTrackOp
        () -> track!(r, (el,), 1; policy=policy)
    else
        task = TrackingTask(el isa Tuple ? el : (el,); policy=policy, loss_report=false)
        () -> execute!(task, r; turns=1)
    end
    for t in 1:turns
        step!()
        snaps[t] = _rounding_host(r)
    end
    return snaps
end

"""
    _rounding_reference_series(big_el, base, turns; rng) -> NamedTuple

The 256-bit reference's own run (`_rounding_series` in BigFloat on the CPU) with the
element-boundary scale recorded inside it (`_ELEMENT_BOUNDARY_SCALE`): `snaps[t]` and
`scale[t]`, the largest |c| over the particles at the input and at every element exit up to
turn t; `plan_ok` whether every `:cpu_tracking_plan` receipt of the run says `:elementwise`
(the scalar plan has no element exit) and the recorder saw `ops x turns` exits; `plan` the
receipts' strategies. A task-managed kind (mutate and restore) takes the larger of its
input's and its output's scale, unhooked. Call inside `_with_exact_reference(T)` at 256 bits.
"""
function _rounding_reference_series(big_el, base, turns::Integer; rng=_cross_backend_point_rng())
    cpu = _contract_policy(CPUThreadsBackend)
    rep = _rounding_widen(base, BigFloat)
    seed = collect(_rounding_maxabs(rep))
    if _rounding_task_managed(big_el)
        managed = _rounding_series(big_el, cpu, rep, turns; rng=rng)
        return (snaps=managed, scale=Dict(turns => max.(seed, collect(_rounding_maxabs(managed[turns])))),
                plan_ok=true, plan=Symbol[:class_protocol], exits=0)
    end
    rec = _ElementBoundaryScale(seed)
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
                task = TrackingTask(big_el isa Tuple ? big_el : (big_el,); policy=cpu, loss_report=false)
                () -> execute!(task, r; turns=1)
            end
            for t in 1:turns
                step!()
                snaps[t] = _rounding_host(r)
                scales[t] = copy(rec.scale)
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
    _verify_exact_reference(big_el, base, turns, rebuild) -> Union{Nothing,String}

The three checks that a 256-bit reference ran in 256 bits (the triage's `verify_reference!`,
validation/rounding_triage.jl; the note's section 1, item 3), `nothing` when all pass, else
the failures in words: every float leaf of the compiled line a BigFloat; a 2^-180 relative
change of the inputs (16 particles) moving the output by less than 2^-100 relative (a
narrowed data path moves it by 0 or by at least 2^-53); a 512-bit run (`rebuild()` called at
512 bits, the reference rebuilt from the T instance) agreeing with the 256-bit one on 16
particles to below 2^-100 of each coordinate's scale. Call inside `_with_exact_reference(T)`
at 256 bits. A failure is red by name in every reader, never a skipped check.
"""
function _verify_exact_reference(big_el, base, turns::Integer, rebuild)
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
    n = min(16, length(coordinate_arrays(base)[1]))
    b16 = _rounding_widen(_rounding_prefix(base, n), BigFloat)
    tracked(el, rep) = (r = _rounding_host(rep); set_global_rng!(seed=_cross_backend_point_rng().seed,
                        method=_cross_backend_point_rng().method); _cross_backend_track!(r, el, cpu, turns); r)
    r0 = tracked(big_el, b16)
    nudged = Phase6DRep((map(v -> v * (1 + big(2.0)^-180), a) for a in coordinate_arrays(b16))...)
    r1 = tracked(big_el, nudged)
    moved = 0.0
    for (a, b) in zip(coordinate_arrays(r0), coordinate_arrays(r1)), i in eachindex(a)
        (isfinite(a[i]) && isfinite(b[i]) && a[i] != 0) || continue
        moved = max(moved, Float64(abs(b[i] - a[i]) / abs(a[i])))
    end
    moved < 2.0^-100 || push!(problems, "a 2^-180 input change moved the output by $(moved) relative (a narrowed data path)")
    r512 = setprecision(BigFloat, 512) do
        tracked(rebuild(), _rounding_widen(b16, BigFloat))
    end
    gap = 0.0
    for (a, b) in zip(coordinate_arrays(r0), coordinate_arrays(r512))
        sc = maximum(v -> isfinite(v) ? abs(Float64(v)) : 0.0, a; init=0.0)
        sc == 0 && continue
        for i in eachindex(a)
            (isfinite(a[i]) && isfinite(b[i])) || continue
            gap = max(gap, Float64(abs(b[i] - a[i])) / sc)
        end
    end
    gap < 2.0^-100 || push!(problems, "the 512-bit run differs by $(gap) of scale")
    return isempty(problems) ? nothing : join(problems, "; ")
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
    built.ok || return (big_el=nothing, ref=nothing, verified=false, problem=built.el)
    ref = _rounding_reference_series(built.el, base, turns; rng=rng)
    problem = _verify_exact_reference(built.el, base, turns, rebuild)
    problem === nothing || return (big_el=built.el, ref=ref, verified=false,
                                   problem="the 256-bit reference failed its verification: $(problem)")
    ref.plan_ok || return (big_el=built.el, ref=ref, verified=false,
        problem="the element-boundary scale was not recorded op by op (the run's :cpu_tracking_plan receipts " *
                "$(ref.plan), $(ref.exits) element exits for $(get(ref, :ops, 0)) ops x $(turns) turns)")
    return (big_el=built.el, ref=ref, verified=true, problem=nothing)
end

_rounding_fmt(v) = v isa Integer ? string(v) : isnan(v) ? "nan" : isinf(v) ? "inf" : v == 0 ? "0" :
    abs(v) < 0.01 ? string(round(v; sigdigits=2)) : abs(v) < 1e6 ? string(round(v; sigdigits=3)) : string(round(v; sigdigits=3))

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
2. G (when the CUDA arm runs: `arms === :both` and a `cuda` policy): per coordinate CPU
   against CUDA over the particles finite on both within `_ROUNDING_G x max(envT, 1)` ulps
   of the scale, envT run only where the difference exceeds `_ROUNDING_G` (lazy); a particle
   lost on one backend only is a violation;
3. X, wherever a 256-bit route exists (`_cross_backend_exact_reference`, run and verified
   inside `_with_exact_reference(T)` at 256 bits, `_verify_exact_reference`, red by name on
   a failure): each arm within `C_A(P) x max(envX, 1)`, P = `_rounding_spec_count` x the
   turn, envX run only beyond `C_A(P)` (lazy); envX above `_ROUNDING_X_C` is category C,
   named and not judged in ulps; a particle the reference keeps and an arm loses (or the
   reverse) is a violation;
4. the untouched check where X runs: a coordinate the reference returns bitwise equal to its
   widened input on every particle it keeps must come back bitwise from each arm;
5. a declared instance (one element spec whose op `_declared_class` declares in `T`): its
   two bounds on the coordinates it bounds at every turn up to its `turns` (G, X and the
   untouched check on the rest), NOT JUDGED above them, named; a line holding a declared
   member: X and the untouched check not judged, named with the member's regime and rows,
   G NOT JUDGED where the member bounds CPU against CUDA in `T`.

Named and never passed: no route (with its declared reason), a C coordinate, a turn with no
survivor, a turn count the class protocol refuses (a task-managed kind at 1 turn), a
declared member, a declared instance above its turns, the CUDA arm not run.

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
coordinates, envX run for it (the stale-declaration tripwire, the note's section 4.1).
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
    task_managed && turns > 1 && push!(named, "$(tag(1)): NOT JUDGED: the class protocol refuses 1 turn " *
        "(a task-managed kind is measured by mutate and restore, which needs at least 2)")
    P1 = _rounding_spec_count(element)
    ops = _rounding_compiled_ops(element)
    members = _rounding_declared_members(ops, T)
    declared = (P1 == 1 && length(ops) == 1 && !isempty(members) && members[1][1] === ops[1]) ? members[1][2] : nothing
    line_members = P1 > 1 ? members : Tuple{Any,DeclaredClass}[]
    member_words = join(("$(nameof(typeof(op))) in \"$(d.regime)\" (docs/todo.md: $(join(("\"$(r)\"" for r in d.todo_rows), ", ")))"
                         for (op, d) in line_members), "; ")
    g_blocked = any(_declared_cpu_cuda(d, T) !== nothing for (_, d) in line_members)

    # ---- the runs
    C1 = _rounding_series(element, cpu, base, turns; rng=rng)
    C2 = _rounding_series(element, cpu, base, turns; rng=rng)
    G1 = nothing
    if cuda_series !== nothing
        G1 = cuda_series(C1)
    elseif arms === :both
        if cuda === nothing
            push!(named, "$(tag(turns)): CPU against CUDA NOT RUN: no CUDA arm (the CUDA half skips loudly)")
        else
            G1 = _rounding_series(element, cuda, base, turns; rng=rng)
        end
    end
    reason = _no_exact_route(element)
    exact = reason === nothing ? _rounding_exact_run(element, T, base, turns, runtime_label, rng, exact_build) :
                                 (big_el=nothing, ref=nothing, verified=false, problem=nothing)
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
    for t in judged
        c1, c2 = C1[t], C2[t]
        alive[t] = _rounding_alive(c1)
        bad = [String(c) for (k, c) in enumerate(_COORDINATE_NAMES) if !isequal(coordinate_arrays(c1)[k], coordinate_arrays(c2)[k])]
        isempty(bad) || push!(violations, "$(tag(t)): the CPU arm is not bitwise against itself in $(join(bad, ", ")) (determinism)")
        if alive[t] == 0
            push!(named, "$(tag(t)): NOT JUDGED: no survivor on the CPU arm")
            continue
        end
        if declared !== nothing && t > declared.turns
            push!(named, "$(tag(t)): NOT JUDGED: above its declared class's $(declared.turns) turns (\"$(declared.regime)\")")
            continue
        end
        r = ref === nothing ? nothing : ref.snaps[t]
        S = ref === nothing ? collect(max.(_rounding_maxabs(base), _rounding_maxabs(c1))) :
                scale_kind === :turn_end ? collect(_rounding_maxabs(r)) : ref.scale[t]
        P = P1 * t
        CA = _rounding_C_A(P)
        g1 = G1 === nothing ? nothing : G1[t]
        cc = g1 === nothing ? nothing : _rounding_distance(g1, c1, S, T)
        dc = (r === nothing || !verified) ? nothing : _rounding_distance(c1, r, S, T)
        dg = (dc === nothing || g1 === nothing) ? nothing : _rounding_distance(g1, r, S, T)
        bounded = declared === nothing ? () : declared.coordinates
        # G
        envT = nothing
        if cc !== nothing
            lost = [(c, getfield(cc, c).lost + getfield(cc, c).gained) for c in _COORDINATE_NAMES if getfield(cc, c).lost + getfield(cc, c).gained > 0]
            isempty(lost) || push!(violations, "$(tag(t)): CPU against CUDA: a particle lost on one backend only (" *
                join(("$(c) on $(k)" for (c, k) in lost), ", ") * ")")
            if g_blocked
                push!(named, "$(tag(t)): CPU against CUDA NOT JUDGED: the line holds a member whose declared class bounds CPU against CUDA in $(T): $(member_words)")
            else
                for c in _COORDINATE_NAMES
                    q = getfield(cc, c).ulps
                    db = c in bounded ? _declared_cpu_cuda(declared, T) : nothing
                    if db !== nothing
                        q <= db || push!(violations, "$(tag(t)): CPU against CUDA $(c) $(_rounding_fmt(q)) ulps of its scale exceeds its declared class's $(db) (\"$(join(declared.todo_rows, "\", \""))\")")
                        continue
                    end
                    q <= _ROUNDING_G && continue
                    envT === nothing && (envT = [maximum(getfield(_rounding_distance(m[t], c1, S, T), cc_).ulps for m in envT_series()) for cc_ in _COORDINATE_NAMES])
                    e = envT[findfirst(==(c), _COORDINATE_NAMES)]
                    q <= _ROUNDING_G * max(e, 1.0) || push!(violations,
                        "$(tag(t)): CPU against CUDA $(c) $(_rounding_fmt(q)) ulps of its scale exceeds $(_ROUNDING_G) x max(envT $(_rounding_fmt(e)), 1) = " *
                        "$(_rounding_fmt(_ROUNDING_G * max(e, 1.0))) (envT: $(_ROUNDING_MEMBERS) CPU runs, inputs moved one ulp)")
                end
            end
        end
        # X and the untouched check
        envX = nothing
        if r !== nothing && verified && !isempty(line_members)
            push!(named, "$(tag(t)): exact check NOT JUDGED (and the untouched check NOT RUN): the line holds a declared member: $(member_words)")
        elseif r !== nothing && verified
            arms_d = dg === nothing ? (("CPU", dc),) : (("CPU", dc), ("CUDA", dg))
            for (arm, d) in arms_d
                lost = [(c, getfield(d, c).lost, getfield(d, c).gained) for c in _COORDINATE_NAMES if getfield(d, c).lost + getfield(d, c).gained > 0]
                isempty(lost) || push!(violations, "$(tag(t)): $(arm) loses or keeps particles the 256-bit reference does not (" *
                    join(("$(c): $(l) lost, $(g) kept" for (c, l, g) in lost), "; ") * ")")
            end
            needX(c) = any(getfield(d, c).ulps > CA for (_, d) in arms_d)
            for c in _COORDINATE_NAMES
                db = c in bounded ? _declared_exact(declared, T) : nothing
                if db !== nothing
                    for (arm, d) in arms_d
                        q = getfield(d, c).ulps
                        if q <= db
                            push!(notes, "$(tag(t)): $(arm) $(c) $(_rounding_fmt(q)) ulps from exact, within its declared class's $(db) (\"$(join(declared.todo_rows, "\", \""))\")")
                        else
                            push!(violations, "$(tag(t)): $(arm) $(c) $(_rounding_fmt(q)) ulps of its scale from the 256-bit result exceeds its declared class's $(db) (\"$(join(declared.todo_rows, "\", \""))\")")
                        end
                    end
                    if witness
                        envX === nothing && (envX = [maximum(getfield(_rounding_distance(m[t], r, S, T), cx).ulps for m in envX_series()) for cx in _COORDINATE_NAMES])
                        e = envX[findfirst(==(c), _COORDINATE_NAMES)]
                        for (arm, d) in arms_d
                            ratio = getfield(d, c).ulps / (CA * max(e, 1.0))
                            ratio > witness_reading.ratio && (witness_reading = (ratio=ratio, coordinate=c, turn=t, arm=arm, envX=e, ulps=getfield(d, c).ulps))
                        end
                    end
                    continue
                end
                needX(c) || continue
                envX === nothing && (envX = [maximum(getfield(_rounding_distance(m[t], r, S, T), cx).ulps for m in envX_series()) for cx in _COORDINATE_NAMES])
                e = envX[findfirst(==(c), _COORDINATE_NAMES)]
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
                         envT=envT === nothing ? NaN : envT[k], envX=envX === nothing ? NaN : envX[k]))
        end
    end
    return (label=String(label), T=T, n=n, turns=turns, violations=violations, named=named, notes=notes, alive=alive,
            declared=declared, members=line_members, rows=rows, declared_worst=declared_worst, witness=witness_reading,
            verified=verified, reference=ref === nothing ? :none : :big256)
end

# ---------------------------------------------------------------------------
# The declarations' rows: docs/todo.md's open rows
# ---------------------------------------------------------------------------

"""
    _todo_open_rows(text=read(docs/todo.md)) -> Dict{String,String}

The rows of `docs/todo.md`'s table, title (the first cell, as written) to state (the second
cell), excluding a row whose state opens with "**closed" (a closed row moves to the archive;
one left in the table reads closed). A declaration's `todo_rows` must each be a key: a
declaration cannot outlive its row (the note's section 4.1).
"""
function _todo_open_rows(text::AbstractString=read(joinpath(pkgdir(@__MODULE__), "docs", "todo.md"), String))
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
Empty when the declaration stands.
"""
function _rounding_declaration_problems(declared::DeclaredClass, witness; open_rows=_todo_open_rows())
    problems = String[]
    for row in declared.todo_rows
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
    _ROUNDING_KEPT_EDGES

The edges of the regime table (`_cross_backend_regime_instances`) whose INSIDE rows the
instance set keeps (the row rule of docs/design/rounding_simplification.md, section 2, as
the census applied it: unit U0, `U0/out/rowrule.out`, 166 of 194 rows per precision): the
edges that survive as the guards of declared classes, and `_ROUNDING_EDGE_BEND_PASS`, whose
outside row read within a factor 2 of its bound. Every other edge's pair collapses to its
outside row (the 28 rows the census collapsed, the same in both precisions). The batch's
next unit moves the kept rows into `_rounding_instances` when it removes the old table.
"""
const _ROUNDING_KEPT_EDGES = (:_ROUNDING_EDGE_QUARTER_TURN, :_ROUNDING_EDGE_HALF_TURN, :_ROUNDING_EDGE_PITCH,
    :_ROUNDING_EDGE_PITCH_MAX, :_ROUNDING_EDGE_TRANSLATION, :_ROUNDING_EDGE_TRANSLATION_MAX,
    :_ROUNDING_EDGE_SOLENOID_STEP, :_ROUNDING_EDGE_NEAR_ROUND_ETA, :_ROUNDING_EDGE_DK_EXTRA_CONTENT,
    :_ROUNDING_EDGE_BEND_PASS)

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

# A stored kernel tracked inside its owner as one slice (the class testset's rule, from `ElementMeta.stored_kernel_of`).
function _rounding_owned(kind::Symbol, spec)
    owner = ELEMENT_META_BY_KIND[kind].stored_kernel_of
    owner === nothing && return spec
    owner === :gaussian_strong_beam && return GaussianStrongBeamSpec(; thin=spec, ns=1)
    throw(ArgumentError("_rounding_owned: a stored kernel of :$(owner); teach the rounding instance set its owner"))
end

# The lattice magnets an instance's compiled line holds, a wrapper's enclosed one included.
function _rounding_magnets(ops)
    out = Any[]
    for op in ops
        inner = op
        while inner isa Union{MisalignedElement,RefTilted,TurnModulated}
            inner = getfield(inner, :inner)
        end
        inner isa LatticeMagnet && push!(out, inner)
        inner isa CompositeLine && append!(out, _rounding_magnets(_element_boundary_plan(inner)))
    end
    return out
end

"""
    _rounding_survival_turns(element, stated=3) -> Int

The largest turn count up to `stated` at which every lattice magnet the instance holds
survives (`_lattice_survives <= _LATTICE_SURVIVAL_THRESHOLD`), a field-free curved frame
exempt (`_lattice_survival_exempt`): the instance table's turns (the owner's answer 5 of
2026-12-11; the census's `U0/out/table_turns_025.out`); 0 when a magnet fails at one pass.
"""
function _rounding_survival_turns(el, stated::Integer=3)
    magnets = [m for m in _rounding_magnets(_rounding_compiled_ops(el)) if !_lattice_survival_exempt(m)]
    for t in stated:-1:1
        all(m -> _lattice_survives(m, t) <= _LATTICE_SURVIVAL_THRESHOLD, magnets) && return t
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
    _rounding_instances(T) -> Vector{NamedTuple{(:label, :element, :turns, :arms, :runtime_label, :aperture)}}

THE instance set the suite's rounding files judge (docs/design/rounding_simplification.md,
section 2), in `T` (Float64 or Float32), built beside the regime table it is derived from:

- every registered kind's class point (`_example_measurement_point`, a stored kernel inside
  its owner as one slice), read off the registry, labelled `class point: <kind>`, and the
  registry example of each kind
  whose point is frozen (`_FROZEN_EXAMPLE_POINTS`), labelled `example: <kind>`;
- the regime table's rows the row rule keeps (`_ROUNDING_KEPT_EDGES`: an inside edge row of
  any other edge collapses to its outside row), a runtime row with its label for its
  256-bit build;
- the rows the census and the owner's answers add (`added: ...`): the strong long magnets,
  the faces' twins with b0 and kn[1], the strong beam across eta, the drift-kick dipoles off
  h, the exact sector bends, the fingerprint's misaligned bend and its decomposition, the
  bodies of many steps, the pitches and translations of the declared ranges' onsets, case L
  at 32 cells;
- the rounding triage's backlog rows (`backlog: ...`), case L at 8 cells among them.

Each row `(label, element, turns, arms, runtime_label, aperture)`: `turns` the largest count
up to 3 at which every lattice magnet it holds survives (`_rounding_survival_turns`; the
backend-consistency script's composed line 2, its beam's, the census's), `arms` `:both` or
`:cpu` (case L: X on the CPU arm alone, its CUDA compile is minutes), `aperture` whether the
instance holds an aperture (its beam's losses are its own: exempt from the survivors check).
"""
function _rounding_instances(::Type{T}) where {T<:Union{Float32,Float64}}
    P(s) = _cross_backend_in_precision(s, T)
    out = NamedTuple{(:label, :element, :turns, :arms, :runtime_label, :aperture)}[]
    for k in sort!(collect(keys(ELEMENT_META_BY_KIND)))
        _rounding_add!(out, "class point: $(k)", P(_rounding_owned(k, _example_measurement_point(k))))
    end
    for k in sort!(collect(keys(_FROZEN_EXAMPLE_POINTS)))
        _rounding_add!(out, "example: $(k)", P(_rounding_owned(k, ELEMENT_META_BY_KIND[k].example)))
    end
    for r in _cross_backend_regime_instances(T)
        (r.edge !== nothing && r.edge[2] === :inside && !(r.edge[1] in _ROUNDING_KEPT_EDGES)) && continue
        _rounding_add!(out, r.label, r.element; runtime_label=r.element isa AbstractTrackOp ? r.label : nothing,
                       stated=r.label == "the backend-consistency script's composed line" ? 2 : 3)
    end
    A(label, spec) = _rounding_add!(out, "added: " * label, P(spec))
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
    near_round(eta) = GaussianStrongBeamSpec(; ns=1, thin=_thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
        sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6)))
    for eta in (0.005, 0.02, 0.05, 0.1, 0.2)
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
    # bodies of many steps (the owner's answer 3)
    for order in (2, 4), nst in (32, 64)
        A("dk body h 0.1 K0 h nst $(nst) o$(order)", SBendSpec(L=1.0, angle=0.1, nst=nst, integrator_order=order, bend_model=:drift_kick))
    end
    # the pitched frame's and the translation's onsets (the owner's answer 3; on magnets: a misaligned marker is the identity)
    for p in (1.0e-4, 2.0e-4)
        A("sextupole x_pitch $(p)", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_pitch=p))
    end
    for dx in (1.0e-3, 3.0e-3)
        A("sextupole x_offset $(dx) (the R1-8 sextupole)", SextupoleSpec(L=0.25, k2=6.0, nst=2, x_offset=dx))
        A("octupole x and y offsets $(dx) (the R1-8 octupole)", OctupoleSpec(L=0.15, k3=80.0, nst=2, x_offset=dx, y_offset=dx))
    end
    _rounding_add!(out, "added: case L, BBSCL ring at 32 cells (321 elements)", _rounding_case_l(T, 32); arms=:cpu)
    # the rounding triage's backlog
    B(label, spec) = _rounding_add!(out, "backlog: " * label, spec isa Tuple ? map(P, spec) : P(spec))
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
    _rounding_add!(out, "backlog: case L, BBSCL ring at 8 cells (81 elements)", _rounding_case_l(T, 8); arms=:cpu)
    allunique(r.label for r in out) || throw(ArgumentError("_rounding_instances: a label appears twice"))
    return out
end
