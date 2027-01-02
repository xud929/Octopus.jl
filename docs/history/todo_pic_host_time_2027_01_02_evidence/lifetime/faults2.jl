# Candidate 2's tree: reclaims in the middle of a collision, and candidate 1's form of the release when it is cut short.
# Every override is a top-level statement of its own, so that the calls after it see it.
include("common.jl"); include("detector.jl"); include("routes_list.jl")
const N = 20_000
err1(e) = first(replace(sprint(showerror, e), "\n" => " "), 110)
run2(t) = (bs = pair(N); execute!(t, bs...; turns=2, start_turn=0); snap(bs))
say(a...) = (println(a...); flush(stdout))
const S0 = mksolver(Float64, :pic, 4, 32; green_cache_growth=0.0); const REF = run2(newtask(S0))
const FORMS = (("indexed", (; green_cache_growth=0.0)), ("indexed nocache", (; green_cache=false)), ("sequential", (; batch_mode=:sequential, green_cache_growth=0.0)),
               ("async", (; batch_mode=:sequential, cuda_batch_fft=false, green_cache_growth=0.0)))
const PLAIN = Dict(n => run2(newtask(mksolver(Float64, :pic, 4, 32; kw...))) for (n, kw) in FORMS)
Core.eval(P, quote
    const U5_RECLAIMS = Ref(0); const U5_HELD = Ref(0)
    _cuda_pic_reclaim_policy() = (mode=:fixed, every=1, check_every=1, threshold=0.0)
    function _cuda_pic_reclaim(workspace)
        U5_RECLAIMS[] += 1; U5_HELD[] += length(workspace.mesh_green_cache.plans)
        CUDA.synchronize()
        _cuda_pic_release_plans!(workspace)
        GC.gc(false)
        CUDA.reclaim()
        return nothing
    end
end)
say("== a reclaim after every batch")
for (n, kw) in FORMS
    P.U5_RECLAIMS[] = 0; P.U5_HELD[] = 0; u5reset()
    d = worst(run2(newtask(mksolver(Float64, :pic, 4, 32; kw...))), PLAIN[n])
    say("  ", n, ": against no reclaim ", @sprintf("%.1e", d), ", reclaims ", P.U5_RECLAIMS[], " giving back ", P.U5_HELD[], " plans | ", u5counts())
end
Core.eval(P, :(_cuda_pic_reclaim_policy() = (mode=:adaptive, every=0, check_every=16, threshold=0.12)))
Core.eval(P, quote      # candidate 1: no `finally`, and the dictionary emptied after the last plan
    const U5_STOP = Ref(0)
    function _cuda_pic_release_plans!(workspace::_CUDAPICWorkspace)
        plans = workspace.mesh_green_cache.plans
        for (k, v) in enumerate(values(plans)); finalize(v); U5_STOP[] == k && throw(InterruptException()); end
        empty!(plans)
        return nothing
    end
    function _cuda_pic_collide!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam, workspace, ctx=nothing)
        l = _cuda_pic_collide_on_route!(solver, beam1, beam2, workspace, ctx)
        _cuda_pic_release_plans!(workspace)
        return l
    end
end)
say("== candidate 1, an interrupt after the first plan is finalized")
const T1 = newtask(S0); const B1 = pair(N)
P.U5_STOP[] = 1
say("  call 0: ", try execute!(T1, B1...; turns=1); "returned" catch e; err1(e) end, ", entries left ", nplans(T1))
P.U5_STOP[] = 0
for i in 1:5; say("  call ", i, ": ", try @sprintf("difference %.1e", worst(run2(T1), REF)) catch e; err1(e) end, ", entries left ", nplans(T1)); end
Base.exit_on_sigint(false)
mutable struct Bomb; x::Int; end
say("== candidate 1, SIGINT while the plans are given back")
for trial in 1:12
    t = newtask(S0); run2(t); w = only(workspaces(t)); bs = pair(N)
    for j in 1:3; b = Bomb(j); finalizer(_ -> ccall(:kill, Cint, (Cint, Cint), getpid(), 2), b); w.mesh_green_cache.plans[(:bomb, j)] = b; end
    got = try execute!(t, bs...; turns=1); sleep(0.01); "returned" catch e; err1(e) end
    try sleep(0.05) catch e; got *= " (late " * err1(e) * ")" end
    dead = count(p -> p isa F.CuFFTPlan && p.handle == 0, values(w.mesh_green_cache.plans)); left = nplans(t)
    filter!(kv -> !(kv.second isa Bomb), w.mesh_green_cache.plans)
    calls = [try @sprintf("%.1e", worst(run2(t), REF)) catch e; "THROWS " * err1(e) end for _ in 1:2]
    say("  trial ", trial, ": ", got, "; entries left ", left, ", finalized plans among them ", dead, "; next calls: ", join(calls, " | "))
end
say("# elapsed ", round(time() - T0; digits=1))
