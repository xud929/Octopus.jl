# Two independent tasks collide at once, each on its own stream: handle hand-overs and results against each task alone.
# ARGS: precision, rounds
include("common.jl"); include("detector.jl"); include("routes_list.jl")
const LK = ReentrantLock()
const TT = ARGS[1] == "Float32" ? Float32 : Float64; const R = parse(Int, ARGS[2]); const N = 20_000
lpair(n) = lock(() -> pair(n), LK)
solo(s) = (bs = lpair(N); t = newtask(s); execute!(t, bs...; turns=6); snap(bs))
for (name, kw) in (("indexed", (; green_cache_growth=0.0)), ("indexed nocache", (; green_cache=false)))
    s() = mksolver(TT, :pic, 6, 64; kw...)
    ref = solo(s()); rep = worst(solo(s()), ref)
    u5reset(); bad = 0.0
    for r in 1:R
        a = Threads.@spawn solo(s()); b = Threads.@spawn solo(s())
        bad = max(bad, worst(fetch(a), ref), worst(fetch(b), ref))
    end
    @printf("%-16s %s two tasks at once, %d rounds: worst against the task alone %.1e, its repeat %.1e | %s | active %d idle %d\n", name, TT, R, bad, rep, u5counts(), active(), idle())
    flush(stdout)
end
println("# elapsed ", round(time() - T0; digits=1))
