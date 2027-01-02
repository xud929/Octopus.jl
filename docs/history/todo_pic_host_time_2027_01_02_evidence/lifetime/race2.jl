# The bare hazard again with two different inputs (race.jl gave both streams the same data, which would hide a shared work area).
include("common.jl"); include("detector.jl")
say(a...) = (println(a...); flush(stdout))
const B = CUDA.CuStream()
function micro(T, g, np, rounds; wait)
    xs = [CUDA.CuArray(Complex{T}.(rand(MersenneTwister(k), ComplexF64, g, g, np))) for k in 1:2]
    want = map(xs) do x; e = copy(x); p = P.plan_fft!(e, (1, 2)); p * e; CUDA.synchronize(); finalize(p); Array(e); end
    bad = 0; worst_ = 0.0
    for _ in 1:rounds
        a = copy(xs[1]); b = copy(xs[2]); CUDA.synchronize()
        p = P.plan_fft!(a, (1, 2)); for _ in 1:3; p * a; end                      # three in a row: still running when the handle moves
        a2 = nothing
        wait && CUDA.synchronize()
        finalize(p)
        CUDA.stream!(B) do; q = P.plan_fft!(b, (1, 2)); q * b; finalize(q); end
        CUDA.synchronize(); CUDA.synchronize(B)
        d = maximum(abs, Array(b) .- want[2]) / maximum(abs, want[2])
        bad += d > 1e-4; worst_ = max(worst_, d)
    end
    say("micro ", T, " ", (g, g, np), " wait before giving back ", wait, ": second stream wrong in ", bad, " of ", rounds, ", worst ", @sprintf("%.1e", worst_), " | ", u5counts()); u5reset()
end
for wait in (false, true), (T, g, np) in ((Float64, 512, 60), (Float64, 768, 30), (Float64, 254, 60), (Float64, 500, 60), (Float64, 254, 1), (Float64, 768, 1)); micro(T, g, np, 20; wait); end
say("# elapsed ", round(time() - T0; digits=1))
