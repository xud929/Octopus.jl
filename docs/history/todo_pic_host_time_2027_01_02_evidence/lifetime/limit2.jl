# The least device memory a run works in. "Available" counts what the device has free and what CUDA.jl's pool still holds unused,
# after a ballast outside the pool has taken the rest. ARGS: precision, grid, slices, turns, available MiB...
include("common.jl")
const TT = ARGS[1] == "Float32" ? Float32 : Float64
const G, NS, TURNS = parse.(Int, ARGS[2:4]); const LEVELS = parse.(Int, ARGS[5:end])
say(a...) = (println(a...); flush(stdout))
const GCS = Ref(0)
Core.eval(P, :(const U5_RECL = Ref(0)))
if hasmethod(P._cuda_pic_reclaim_if_pressure, Tuple{Any,Any})
    Core.eval(P, :(function _cuda_pic_reclaim_if_pressure(policy, workspace)
        CUDA.free_memory() / CUDA.total_memory() < policy.threshold || return nothing
        U5_RECL[] += 1; _cuda_pic_reclaim(workspace); return nothing
    end))
else
    Core.eval(P, :(function _cuda_pic_reclaim_if_pressure(policy)
        CUDA.free_memory() / CUDA.total_memory() < policy.threshold || return nothing
        U5_RECL[] += 1; _cuda_pic_reclaim(); return nothing
    end))
end
if get(ENV, "U5_MUTANT", "") == "hold"
    Core.eval(P, :(function _cuda_pic_reclaim(workspace); CUDA.synchronize(); GC.gc(false); CUDA.reclaim(); return nothing; end))
    say("# mutant: a reclaim keeps the held plans")
end
free() = Int(CUDA.free_memory()) >> 20; held() = CUDA.cached_memory() >> 20; used() = CUDA.used_memory() >> 20
function trial(level)
    bs = pair(200_000); t = newtask(PICPoissonSolver{TT}(; slicing=slicing(NS), grid=(G, G))); P.U5_RECL[] = 0
    w1 = @elapsed execute!(t, bs...; turns=1)
    w = @elapsed execute!(t, bs...; turns=TURNS)
    ok = all(x -> all(v -> all(isfinite, v), x), snap(bs))
    return @sprintf("ran, first turn %.0f ms, then %.0f ms/turn, reclaims %d, pool used %d reserved %d, free %d, finite %s", 1e3w1, 1e3w / TURNS, P.U5_RECL[], used(), held(), free(), ok)
end
trial(0)
for level in LEVELS
    for _ in 1:4; GC.gc(); CUDA.synchronize(); CUDA.reclaim(); end
    kept = idle(); empty!(F.idle_handles)      # 6.3.1 does not free idle FFT handles in a reclaim: start each level without them
    avail() = free() + held() - used()
    before = @sprintf("before the ballast: free %d, pool used %d reserved %d, handles active %d idle %d (idle after the reclaim %d), smi %d", free(), used(), held(), active(), idle(), kept, smi())
    take = avail() - level; take = min(take, free() - 64)
    take <= 0 && (say(TT, " ", G, " level ", level, " skipped, only ", avail(), " MiB available; ", before); continue)
    r = Ref{CC.CUdeviceptr}(); CC.cuMemAlloc_v2(r, take << 20)
    a = avail()
    out = try trial(level) catch e; "FAILED " * first(replace(sprint(showerror, e), "\n" => " "), 160) end
    say(TT, " ", G, " slices ", NS, " available ", a, " MiB: ", out, " | ", before)
    CC.cuMemFree_v2(r[])
end
say("# elapsed ", round(time() - T0; digits=1))
