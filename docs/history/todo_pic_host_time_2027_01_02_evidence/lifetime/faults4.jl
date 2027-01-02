# A collision that throws part way, then the same task again: what is left behind, and does it reach the next result?
# ARGS: budget seconds. Runs on both trees.
include("common.jl"); include("routes_list.jl")
const BUDGET = parse(Float64, ARGS[1]); const N = 20_000
Core.eval(P, quote
    const U5_TRIP = Ref{Any}(nothing); const U5_SEEN = Dict{Symbol,Int}()
    function _cuda_pic_add_time!(::Nothing, field::Symbol, t0::UInt64)
        U5_SEEN[field] = get(U5_SEEN, field, 0) + 1
        trip = U5_TRIP[]
        trip === nothing && return nothing
        trip[1] === field || return nothing
        (trip[2][] -= 1) == 0 && throw(trip[3])
        return nothing
    end
end)
err1(e) = first(replace(sprint(showerror, e), "\n" => " "), 110)
run2(t) = (bs = pair(N); execute!(t, bs...; turns=2, start_turn=0); snap(bs))
function poison!(t)
    nan!(a) = a isa CUDA.CuArray && eltype(a) <: Union{AbstractFloat,Complex} && fill!(a, eltype(a)(NaN))
    for w in workspaces(t)
        for e in values(w.wavefront_cache); foreach(nan!, e isa NamedTuple ? values(e.arrays) : (e,)); end
        foreach(nan!, (w.batch_charges, w.batch_Ex, w.batch_Ey, w.charges...))
    end
end
# growth 0: an entry of the Green cache is used again only for the identical mesh, so a clean task is the reference.
const ROUTES = [(:pic, "indexed", (; green_cache_growth=0.0)), (:pic, "indexed nocache", (; green_cache=false)),
                (:pic, "node", (; interaction_grid=:node, green_cache_growth=0.0)),
                (:pic, "sequential", (; batch_mode=:sequential, green_cache_growth=0.0)),
                (:gpic, "indexed", (; green_cache_growth=0.0))]
const PHASES = [(:green_build_fft, 3), (:field_deposit, 2), (:green_lookup, 40), (:field_fft, 3), (:field_derivative, 4), (:kick, 5)]
for (kind, name, kw) in ROUTES
    s = mksolver(Float64, kind, 4, 32; kw...)
    empty!(P.U5_SEEN); ref = run2(newtask(s)); seen = copy(P.U5_SEEN)
    floor_ = worst(run2(newtask(s)), ref)
    @printf("== %s %s: repeat %.1e\n", kind, name, floor_)
    for (field, k0) in PHASES, E in (ErrorException("U5"), InterruptException())
        time() - T0 > BUDGET && break
        k = min(k0, get(seen, field, 0)); k == 0 && continue
        t = newtask(s); bs = pair(N); P.U5_TRIP[] = (field, Ref(k), E); a0 = active()
        got = try execute!(t, bs...; turns=2); "nothing thrown" catch e; err1(e) end
        P.U5_TRIP[] = nothing
        left, held = nplans(t), active() - a0
        E isa InterruptException && poison!(t)          # the worst a dirty buffer can hold
        out = try @sprintf("%.1e", worst(run2(t), ref)) catch e; "THROWS " * err1(e) end
        @printf("  %-16s #%d %-14s thrown: %-26s plans left %2d, handles held %3d | same task again: %s, plans %d\n",
                field, k, E isa InterruptException ? "interrupt+NaN" : "error", got, left, held, out, nplans(t)); flush(stdout)
    end
end
Base.exit_on_sigint(false)
mutable struct Bomb; x::Int; end
CAND && println("== SIGINT while the plans are given back (the signal is sent from a finalizer among the plans)")
const S1 = mksolver(Float64, :pic, 4, 32; green_cache_growth=0.0); const REF1 = run2(newtask(S1))
CAND && for trial in 1:12
    t = newtask(S1); run2(t); w = only(workspaces(t)); bs = pair(N)
    for j in 1:3; b = Bomb(j); finalizer(_ -> ccall(:kill, Cint, (Cint, Cint), getpid(), 2), b); w.mesh_green_cache.plans[(:bomb, j)] = b; end
    got = try execute!(t, bs...; turns=1); sleep(0.01); "returned" catch e; err1(e) end
    try sleep(0.05) catch e; got *= " (late " * err1(e) * ")" end
    dead = count(p -> p isa F.CuFFTPlan && p.handle == 0, values(w.mesh_green_cache.plans)); left = nplans(t)
    filter!(kv -> !(kv.second isa Bomb), w.mesh_green_cache.plans)
    calls = [try @sprintf("%.1e", worst(run2(t), REF1)) catch e; "THROWS " * err1(e) end for _ in 1:2]
    println("  trial ", trial, ": ", got, "; entries left ", left, ", finalized plans among them ", dead, "; next calls: ", join(calls, " | ")); flush(stdout)
end
println("# elapsed ", round(time() - T0; digits=1))
