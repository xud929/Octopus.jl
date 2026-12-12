# U5 copy of U0/probes/u0_census_lib.jl (2026-12-11): WT is the loaded Octopus (pkgdir), the seams the U5 copy; the ParticleLinear6D seam skipped where its refusal is not found; nothing else changed.
# U0's census library (the rounding simplification batch, 2026-12-11; tree 65d772b). PROBE ONLY: nothing under src/
# changes; the seams below are methods installed by name into the running session (type piracy, as unit M's were).
#
# What it measures, per instance and precision T, on the first N particles of `_contract_default_initial_rep(N, T)`
# at `_cross_backend_point_rng()` (the triage's beam), turn by turn (the triage's T4 protocol, `series`: one turn after
# another on one task, a snapshot at every turn 1..turns; the reader's protocol of the note's section 1):
# - the CPU arm twice and the CUDA arm twice (determinism E, per turn), the CUDA work under the GPU lock;
# - the 256-bit reference: the T instance with every stored floating-point parameter rounded through T and then widened
#   exactly (`bigT`: the note's "widening through T", question 11; unit M's `rounded_spec` generalized to nested specs,
#   tuples, vectors and turn tables), on the T beam widened exactly, tracked on the CPU with unit M's seams installed
#   (the strong beams' three, the draw seam with the arm's type as shadow, the turn-table seam, ParticleLinear6D's
#   BigFloat; the runtime RF rows rebuilt by their own builder from the rounded literals); verified by the triage's three
#   checks (`verify_reference!`: leaves, 2^-180 nudge, 512-bit on 16 particles), the 512-bit build rebuilt by `bigT`;
# - the element-boundary scale S_elem(t), recorded INSIDE the reference's own run: while `SCALE_ACC[]` is set, a
#   BigFloat batch on the CPU is tracked op by op over the batch (the host plan's elementwise strategy,
#   `_host_line_plan`, one op per spec) and after every op the largest |c| over the finite particles updates the
#   accumulator (`u0_hooked_plan!`); the input's max |c| seeds it. A check per run: the number of op exits recorded,
#   and the hooked reference's first 16 particles bitwise against an unhooked 16-particle run (the class protocol);
# - today's scale S_turn(t): the largest |c| of the reference at turn t over its finite particles;
# - per turn and coordinate the absolute distances: each arm from the reference (d), the 8 envX members (each input
#   coordinate moved one float in T, `perturbed`, tracked in 256 bits) from the reference, the 8 envT members (the same
#   inputs tracked on the CPU in T) from the unperturbed CPU run, CPU against CUDA; the particles lost on one side;
#   CPU against CUDA in today's own metric (`_cross_backend_agreement`'s ulps of its scale);
# - the untouched check: a coordinate the reference returns bitwise equal to its widened input for every particle finite
#   in the reference at turn t; each arm's particles that moved it (count, largest |move|);
# - timings (wall seconds, pinned): each arm's first and second run, the reference's 1-particle warm-up (its compile)
#   and its N run, envX's 8 runs, envT's 8 runs, the verification.
# The ulps, the verdicts and the categories are formed by the post-processor from these raw numbers (u0_post.py).
using Octopus
const WT = pkgdir(Octopus)
ENV["OCTOPUS_TRIAGE_GPU_LOCK"] = get(ENV, "U0_GPU_LOCK", "/tmp/claude-octopus-sb1/U0/gpu.lock")
include(joinpath(@__DIR__, "u5_seams.jl"))
using Random, Printf, Logging
install_strong_route()
install_draw_seam()
# the turn-table seam (unit M's m2_measure.jl): a widened table carries the digest of the table it came from
@eval Octopus._resolve_turn_rule(rule::Octopus.TurnTable{BigFloat}, slot::Integer, ::Type{T}) where {T} = rule
# ParticleLinear6D with BigFloat allowed (unit M's m3_particle_tunes.jl, the source read from this worktree)
let src = read(joinpath(WT, "src/elements/particle_tunes.jl"), String)
    i = first(findfirst("function ParticleLinear6D(spec::ElementSpec{:linear6d}, method::Symplectic6DMap)", src))
    j = last(findnext("\nend\n", src, i))
    body = src[i:j]
    # U5: on 7931719 the refusal moved; case L holds no ParticleLinear6D, so the seam is skipped where it is not found
    if occursin("T in (Float32, Float64) ||", body)
        Core.eval(Octopus, Meta.parse(replace(body, "T in (Float32, Float64) ||" => "T in (Float32, Float64, BigFloat) ||")))
    else
        println("u5_census_lib: the ParticleLinear6D BigFloat seam is not installed (refusal not found; no ParticleLinear6D on case L)")
    end
end

# ---------------------------------------------------------------------------------------------------------------------
# the widening through T
rt(::Type{T}, v::Float64) where {T} = Float64(T(v))
rt(::Type{T}, v::Tuple) where {T} = map(x -> rt(T, x), v)
rt(::Type{T}, v::AbstractArray{<:AbstractFloat}) where {T} = map(x -> rt(T, x), v)
rt(::Type{T}, v::Vector{Octopus.LineEntry}) where {T} = map(e -> rt(T, e), v)
rt(::Type{T}, e::Octopus.LineEntry) where {T} = Octopus.LineEntry(rt(T, e.spec), e.path, e.tags, e.overrides)
# a WhiteNoise rule's sigma: rounded through T and widened (U0_WHITENOISE=big, the default) or rounded through T and
# kept Float64 (=f64: the leaf check then names it)
rt(::Type{T}, v::Octopus.WhiteNoise{Float64}) where {T} = get(ENV, "U0_WHITENOISE", "big") == "big" ?
    Octopus.WhiteNoise{BigFloat}(BigFloat(T(v.sigma)), v.rng_id) : Octopus.WhiteNoise{Float64}(Float64(T(v.sigma)), v.rng_id)
rt(::Type{T}, v::Octopus.TurnTable) where {T} =
    Octopus.TurnTable{BigFloat}(BigFloat.(T.(v.offsets)), v.digest, v.name, v.resolved_seed)
function rt(::Type{T}, v::ElementSpec{K}) where {T,K}
    ElementSpec{K}(Dict{Symbol,Any}(k => (k === :numeric_type ? x : rt(T, x)) for (k, x) in getfield(v, :params)))
end
# a particle-tune source (a tune value in a `_ParticleTuneGroup`): rounded through T and widened (U0_TUNESRC=big, the
# default) or left as stored (=keep: the leaf check then names it, as on 634d7d3)
rt_src(::Type{T}, s::Float64) where {T} = get(ENV, "U0_TUNESRC", "big") == "big" ? BigFloat(T(s)) : s
rt_src(::Type{T}, s) where {T} = s
rt(::Type{T}, v::Octopus._ParticleTuneSources) where {T} =
    Octopus._ParticleTuneSources(map(g -> Octopus._ParticleTuneGroup(g.planes, rt_src(T, g.source), g.mode), v.groups))
rt(::Type{T}, v) where {T} = v
function bigT(el, ::Type{T}) where {T}
    el isa Tuple && return map(e -> bigT(e, T), el)
    el isa ElementSpec || throw(ArgumentError("a $(nameof(typeof(el))) is built by its row, not widened"))
    return O._cross_backend_in_precision(rt(T, el), BigFloat)
end
# the runtime RF rows (unit M's m3_runtime_rows.jl builders), the spec's literals rounded through T first
rf_spec(L, e0) = ThinRFCavitySpec(400.8e6; voltage=0.0, e0=e0, mc2=PMASS_EV, L=L)
const RUNTIME_BUILDERS = Dict(
    "rf bare, zero voltage, thin" => (W, T) -> compile_runtime(O._cross_backend_in_precision(rt(T, rf_spec(0.0, 275.0e9)), W)),
    "rf bare, zero voltage, thick" => (W, T) -> compile_runtime(O._cross_backend_in_precision(rt(T, rf_spec(0.5, 275.0e9)), W)),
    "rf surveyed, zero voltage, thin" => (W, T) -> O._attach_survey(compile_runtime(O._cross_backend_in_precision(rt(T, rf_spec(0.0, 2.5e9)), W)), W(T(100.0))),
    "rf surveyed, zero voltage, thick" => (W, T) -> O._attach_survey(compile_runtime(O._cross_backend_in_precision(rt(T, rf_spec(0.5, 2.5e9)), W)), W(T(100.0))))

# ---------------------------------------------------------------------------------------------------------------------
# the element-boundary scale hook
const SCALE_ACC = Ref{Any}(nothing)
const SCALE_OPS = Ref(0)
u0_hook_on(rep) = SCALE_ACC[] !== nothing && applicable(coordinate_arrays, rep) &&
                  eltype(first(coordinate_arrays(rep))) === BigFloat
function u0_update_scale!(rep)
    acc = SCALE_ACC[]
    arrs = coordinate_arrays(rep)
    for k in 1:6
        m = acc[k]
        for v in arrs[k]
            f = Float64(v)
            isfinite(f) || continue
            a = abs(f)
            a > m && (m = a)
        end
        acc[k] = m
    end
    SCALE_OPS[] += 1
    return nothing
end
# a CompositeLine (a `:line` spec's compiled form) is expanded into its members, so each member spec's exit is an
# element exit of the scale (its ops are a flat tuple of runtime elements, applied in order)
u0_flat!(out, op) = op isa Octopus.CompositeLine ? (foreach(o -> u0_flat!(out, o), op.ops); out) : push!(out, op)
function u0_hooked_plan!(rep, ops0::Vector{Any}, turns, policy, ctx)
    ops = Any[]
    foreach(o -> u0_flat!(ops, o), ops0)
    Octopus._record_execution!(:cpu_tracking_plan, CPUThreadsBackend,
        (strategy=:elementwise, operations=length(ops), workers=policy.threads))
    for turn in 1:turns
        turn_ctx = ctx === nothing ? nothing : Octopus.with_turn(ctx, ctx.turn + Int64(turn - 1))
        for op in ops
            Octopus._track_cpu_one_batch!(rep, op, policy, turn_ctx)
            u0_update_scale!(rep)
        end
    end
    return nothing
end
# the CPU route's three entries, each with the hook first and its original body after (src/track/phase6d_track.jl)
@eval Octopus function _track_cpu_fused_admitted!(rep, elems, turns, policy::ResolvedCPUExecutionPolicy,
                                                  ctx::TrackingContext)
    Main.u0_hook_on(rep) && return Main.u0_hooked_plan!(rep, _host_line_plan(elems), turns, policy, ctx)
    for turn in 1:turns
        turn_ctx = with_turn(ctx, ctx.turn + Int64(turn - 1))
        _run_logical_workers(policy.threads) do worker, nworkers
            for index in worker:nworkers:length(rep)
                @inbounds rep[index] = fusedTrack(turn_ctx, elems, turn_ctx.index_offset + index, rep[index]...)
            end
        end
    end
    return nothing
end
@eval Octopus function _track_cpu_fused_contextless!(rep, elems, turns, policy::ResolvedCPUExecutionPolicy)
    Main.u0_hook_on(rep) && return Main.u0_hooked_plan!(rep, _host_line_plan(elems), turns, policy, nothing)
    for turn in 1:turns
        _run_logical_workers(policy.threads) do worker, nworkers
            for index in worker:nworkers:length(rep)
                @inbounds rep[index] = fusedTrack(elems, rep[index]...)
            end
        end
    end
    return nothing
end
@eval Octopus function _track_cpu_host_plan!(rep, ops::Vector{Any}, turns, policy, ctx)
    Main.u0_hook_on(rep) && return Main.u0_hooked_plan!(rep, ops, turns, policy, ctx)
    arrays = applicable(coordinate_arrays, rep) ? coordinate_arrays(rep) : nothing
    T = arrays === nothing ? nothing : eltype(first(arrays))
    if T === nothing || !_host_coordinate_arrays_independent(arrays) || !_host_batches_preserve_type(ops, T, ctx)
        return _track_cpu_host_scalar!(rep, _HostLineMap(ops), turns, policy, ctx)
    end
    _record_execution!(:cpu_tracking_plan, CPUThreadsBackend,
        (strategy=:elementwise, operations=length(ops), workers=policy.threads))
    for turn in 1:turns
        turn_ctx = ctx === nothing ? nothing : with_turn(ctx, ctx.turn + Int64(turn - 1))
        for op in ops
            _track_cpu_one_batch!(rep, op, policy, turn_ctx)
        end
    end
    return nothing
end

# ---------------------------------------------------------------------------------------------------------------------
# instances
quiet(f) = with_logger(f, NullLogger())
"""The number of element specs an instance holds (P per turn): a spec or a runtime op 1, a tuple its length, a
`:line` spec its members."""
function n_specs(el)
    el isa Tuple && return sum(n_specs, el)
    if el isa ElementSpec && O.kind(el) === :line
        p = getfield(el, :params)
        haskey(p, :entries) && return sum(e -> n_specs(e.spec), p[:entries])
        return 1
    end
    return 1
end
task_managed(el) = el isa ElementSpec && O._requires_tracking_task(typeof(el))

"""The reference's builder for an instance in T: a runtime row by its builder, everything else by `bigT`."""
function big_builder(inst)
    haskey(RUNTIME_BUILDERS, inst.label) && return (el, T) -> RUNTIME_BUILDERS[inst.label](BigFloat, T)
    # U0_LITERAL=1: the reference from the stored literals widened as today's triage does (`widen_big`), for the
    # comparison of the two references (the parameters' rounding to T, question 11)
    get(ENV, "U0_LITERAL", "0") == "1" && return (el, T) -> widen_big(el)
    return (el, T) -> bigT(el, T)
end

# ---------------------------------------------------------------------------------------------------------------------
# runs
"""Turn-by-turn snapshots 1..turns of `el` on `policy` (the triage's `series`), or, for a task-managed element, the
class protocol's single run at `turns` (its 1-turn judgement refused)."""
function snaps(el, policy, rep, turns)
    task_managed(el) && return Dict(turns => tracked(el, policy, rep, turns))
    return series(el, policy, rep, collect(1:turns))
end
maxabs(rep, k) = maximum((abs(Float64(v)) for v in coordinate_arrays(rep)[k] if isfinite(Float64(v))); init=0.0)
"""The reference's snapshots and the element-boundary scale per turn, recorded in its own run."""
function ref_snaps(big_el, rep_big, turns, el)
    acc = [maxabs(rep_big, k) for k in 1:6]
    SCALE_OPS[] = 0
    if task_managed(el)
        out = Dict(turns => tracked(big_el, CPU, rep_big, turns))
        selem = Dict(turns => [max(acc[k], maxabs(out[turns], k)) for k in 1:6])
        return out, selem, -1
    end
    r = to_backend(rep_big, CPU)
    set_global_rng!(seed=RNG_POINT.seed, method=RNG_POINT.method)
    out = Dict{Int,Any}(); selem = Dict{Int,Vector{Float64}}()
    step! = if big_el isa O.AbstractTrackOp
        () -> track!(r, (big_el,), 1; policy=CPU)
    else
        task = TrackingTask(big_el isa Tuple ? big_el : (big_el,); policy=CPU, loss_report=false)
        () -> execute!(task, r; turns=1)
    end
    SCALE_ACC[] = acc
    try
        for t in 1:turns
            step!()
            out[t] = host(r)
            # the turn end is an element exit too; the max over it is already in acc when the hook ran
            selem[t] = [max(acc[k], maxabs(out[t], k)) for k in 1:6]
        end
    finally
        SCALE_ACC[] = nothing
    end
    return out, selem, SCALE_OPS[]
end

# per coordinate: largest |a - r| over particles finite on both; lost (r finite, a not); gained (a finite, r not)
function absdist(a_rep, r_rep)
    out = Vector{NTuple{3,Float64}}(undef, 6)
    for k in 1:6
        a = coordinate_arrays(a_rep)[k]; r = coordinate_arrays(r_rep)[k]
        d = 0.0; lost = 0; gained = 0
        for i in eachindex(a)
            fa = isfinite(a[i]); fr = isfinite(r[i])
            if !(fa && fr)
                fr && !fa && (lost += 1); fa && !fr && (gained += 1)
                continue
            end
            v = (a[i] isa BigFloat || r[i] isa BigFloat) ? Float64(abs(big(a[i]) - big(r[i]))) : abs(Float64(a[i]) - Float64(r[i]))
            v > d && (d = v)
        end
        out[k] = (d, Float64(lost), Float64(gained))
    end
    return out
end
alive(rep) = count(i -> all(isfinite(coordinate_arrays(rep)[k][i]) for k in 1:6), eachindex(coordinate_arrays(rep)[1]))
bitwise_eq(a, b) = all(k -> isequal(coordinate_arrays(a)[k], coordinate_arrays(b)[k]), 1:6)
"""The untouched check at one turn: per coordinate, whether the reference left it bitwise equal to its widened input on
every particle it keeps finite, and for each arm the particles that moved it there (count, largest |move|)."""
function untouched(ref, inp, arms)
    res = Any[]
    for k in 1:6
        r = coordinate_arrays(ref)[k]; x0 = coordinate_arrays(inp)[k]
        keep = [i for i in eachindex(r) if isfinite(r[i])]
        un = !isempty(keep) && all(i -> r[i] == big(x0[i]), keep)
        moves = Tuple{Int,Float64}[]
        for a in arms
            if a === nothing || !un
                push!(moves, (0, 0.0)); continue
            end
            av = coordinate_arrays(a)[k]
            n = 0; m = 0.0
            for i in keep
                isequal(av[i], x0[i]) && continue
                n += 1
                isfinite(av[i]) && (m = max(m, abs(Float64(av[i]) - Float64(x0[i]))))
            end
            push!(moves, (n, m))
        end
        push!(res, (un, moves))
    end
    return res
end

# ---------------------------------------------------------------------------------------------------------------------
"""One instance in one precision. Returns a Dict of raw numbers; `rows` holds one NamedTuple per (turn, coordinate)."""
function census(inst, ::Type{T}, base; turns=nothing, envx=true, envt=true, gpu=true, verify=true) where {T}
    rec = Dict{Symbol,Any}(:label => inst.label, :group => inst.group, :kind => inst.kind, :T => T, :N => length(base.x),
                           :notes => String[], :error => nothing, :times => Dict{Symbol,Float64}())
    tm = rec[:times]
    el = try
        quiet(() -> inst.build(T))
    catch err
        rec[:error] = "build: " * short(err); return rec
    end
    ct = turns === nothing ? O._tracked_rounding_class(el).turns : turns
    rec[:turns] = ct
    rec[:P1] = n_specs(el)
    rec[:task_managed] = task_managed(el)
    tlist = task_managed(el) ? [ct] : collect(1:ct)
    rec[:tlist] = tlist
    # ---- CUDA (under the lock)
    G1 = G2 = nothing
    if gpu && GPU !== nothing
        try
            with_gpu_lock() do
                t0 = time(); G1 = quiet(() -> snaps(el, GPU, base, ct)); tm[:gpu1] = time() - t0
                t0 = time(); G2 = quiet(() -> snaps(el, GPU, base, ct)); tm[:gpu2] = time() - t0
            end
        catch err
            push!(rec[:notes], "CUDA: " * short(err)); G1 = G2 = nothing
        end
    else
        push!(rec[:notes], "CUDA arm not run" * (gpu ? " (no device)" : " (a :cpu row)"))
    end
    # ---- CPU
    C1 = C2 = nothing
    try
        t0 = time(); C1 = quiet(() -> snaps(el, CPU, base, ct)); tm[:cpu1] = time() - t0
        t0 = time(); C2 = quiet(() -> snaps(el, CPU, base, ct)); tm[:cpu2] = time() - t0
    catch err
        rec[:error] = "CPU: " * short(err); return rec
    end
    rec[:alive_cpu] = Dict(t => alive(C1[t]) for t in tlist)
    G1 === nothing || (rec[:alive_gpu] = Dict(t => alive(G1[t]) for t in tlist))
    # ---- the reference
    R = nothing; selem = nothing; big_el = nothing
    rec[:ref] = :none
    EX = nothing
    DRAW_SHADOW[] = T
    try
        try
            big_el = quiet(() -> big_builder(inst)(el, T))
            t0 = time(); quiet(() -> ref_snaps(big_el, widen_rep(prefix(base, 1), BigFloat), ct, el)); tm[:ref_warm] = time() - t0
            t0 = time()
            R, selem, nops = quiet(() -> ref_snaps(big_el, widen_rep(base, BigFloat), ct, el))
            tm[:ref] = time() - t0
            rec[:ref] = :big256
            rec[:hook_ops] = nops
        catch err
            rec[:ref_reason] = short(err)
            push!(rec[:notes], "no 256-bit reference: " * short(err))
        end
        if R !== nothing && verify
            t0 = time()
            try
                quiet(() -> verify_reference!(rec, big_el, base, ct))
                # the hook's own check: an unhooked 16-particle run of the class protocol against the hooked run
                n16 = min(16, length(base.x))
                u16 = quiet(() -> tracked(big_el, CPU, widen_rep(prefix(base, n16), BigFloat), ct))
                rec[:hook_bitwise] = bitwise_eq(u16, prefix(R[ct], n16))
            catch err
                rec[:ref_check] = "verification failed to run: " * short(err); rec[:ref_ok] = false
            end
            tm[:verify] = time() - t0
        end
        rec[:alive_ref] = R === nothing ? nothing : Dict(t => alive(R[t]) for t in tlist)
        # ---- envX
        members = [perturbed(base, m) for m in 1:MEMBERS]
        if R !== nothing && envx
            t0 = time()
            try
                EX = [quiet(() -> snaps(big_el, CPU, widen_rep(pb, BigFloat), ct)) for pb in members]
            catch err
                push!(rec[:notes], "envX failed: " * short(err)); EX = nothing
            end
            tm[:envX] = time() - t0
        end
    finally
        DRAW_SHADOW[] = nothing
    end
    # ---- envT
    ET = nothing
    if envt
        t0 = time()
        ET = [quiet(() -> snaps(el, CPU, pb, ct)) for pb in [perturbed(base, m) for m in 1:MEMBERS]]
        tm[:envT] = time() - t0
    end
    # ---- the numbers per turn and coordinate
    rows = Any[]
    for t in tlist
        c1 = C1[t]; c2 = C2[t]
        g1 = G1 === nothing ? nothing : G1[t]; g2 = G2 === nothing ? nothing : G2[t]
        r = R === nothing ? nothing : R[t]
        E_cpu = !bitwise_eq(c1, c2)
        E_gpu = g1 === nothing ? missing : !bitwise_eq(g1, g2)
        dc = r === nothing ? nothing : absdist(c1, r)
        dg = (r === nothing || g1 === nothing) ? nothing : absdist(g1, r)
        cc = g1 === nothing ? nothing : absdist(g1, c1)
        ag = g1 === nothing ? nothing : O._cross_backend_agreement(c1, g1)
        ex = (EX === nothing) ? nothing : [maximum(absdist(m[t], r)[k][1] for m in EX) for k in 1:6]
        et = (ET === nothing) ? nothing : [maximum(absdist(m[t], c1)[k][1] for m in ET) for k in 1:6]
        un = r === nothing ? nothing : untouched(r, base, (c1, g1))
        for k in 1:6
            push!(rows, (t=t, c=COORDS[k],
                S_in=maxabs(base, k),
                S_turn=r === nothing ? NaN : maxabs(r, k),
                S_elem=r === nothing ? NaN : selem[t][k],
                S_cpu=maxabs(c1, k),
                d_cpu=dc === nothing ? NaN : dc[k][1], lost_cpu=dc === nothing ? 0.0 : dc[k][2], gained_cpu=dc === nothing ? 0.0 : dc[k][3],
                d_gpu=dg === nothing ? NaN : dg[k][1], lost_gpu=dg === nothing ? 0.0 : dg[k][2], gained_gpu=dg === nothing ? 0.0 : dg[k][3],
                envX=ex === nothing ? NaN : ex[k], envT=et === nothing ? NaN : et[k],
                cc=cc === nothing ? NaN : cc[k][1],
                cc_today=ag === nothing ? NaN : getfield(ag, COORDS[k]).ulps_of_scale,
                cc_bitwise=ag === nothing ? false : getfield(ag, COORDS[k]).bitwise,
                cc_lost_one=ag === nothing ? 0 : getfield(ag, COORDS[k]).lost_one_backend,
                E_cpu=E_cpu, E_gpu=E_gpu,
                untouched=un === nothing ? false : un[k][1],
                un_cpu_n=un === nothing ? 0 : un[k][2][1][1], un_cpu_m=un === nothing ? 0.0 : un[k][2][1][2],
                un_gpu_n=un === nothing ? 0 : un[k][2][2][1], un_gpu_m=un === nothing ? 0.0 : un[k][2][2][2]))
        end
    end
    rec[:rows] = rows
    return rec
end

const ROW_KEYS = (:t, :c, :S_in, :S_turn, :S_elem, :S_cpu, :d_cpu, :lost_cpu, :gained_cpu, :d_gpu, :lost_gpu, :gained_gpu,
                  :envX, :envT, :cc, :cc_today, :cc_bitwise, :cc_lost_one, :E_cpu, :E_gpu, :untouched, :un_cpu_n, :un_cpu_m,
                  :un_gpu_n, :un_gpu_m)
tsvv(v) = v isa AbstractFloat ? (isnan(v) ? "nan" : repr(Float64(v))) : v === missing ? "missing" : string(v)
function write_rec(io_rows, io_inst, rec)
    tm = rec[:times]
    println(io_inst, join(Any[rec[:label], rec[:group], rec[:kind], rec[:T], rec[:N], get(rec, :turns, -1), get(rec, :P1, -1),
        get(rec, :task_managed, false), rec[:ref], get(rec, :ref_ok, "-"), replace(get(rec, :ref_check, get(rec, :ref_reason, "-")), '\t' => ' '),
        get(rec, :hook_ops, -1), get(rec, :hook_bitwise, "-"),
        join(("$(k)=$(@sprintf("%.3f", v))" for (k, v) in sort!(collect(tm); by=first)), ","),
        string(get(rec, :alive_cpu, "-")), string(get(rec, :alive_gpu, "-")), string(get(rec, :alive_ref, "-")),
        rec[:error] === nothing ? "-" : rec[:error], replace(join(rec[:notes], " | "), '\t' => ' ')], '\t'))
    flush(io_inst)
    rec[:error] === nothing || return
    for r in rec[:rows]
        println(io_rows, join(Any[rec[:label], rec[:T], rec[:N], (tsvv(getfield(r, k)) for k in ROW_KEYS)...], '\t'))
    end
    flush(io_rows)
end
const INST_HEADER = join(["label", "group", "kind", "T", "N", "turns", "P1", "task_managed", "ref", "ref_ok", "ref_check",
                          "hook_ops", "hook_bitwise", "times", "alive_cpu", "alive_gpu", "alive_ref", "error", "notes"], '\t')
const ROW_HEADER = join(vcat(["label", "T", "N"], string.(collect(ROW_KEYS))), '\t')
