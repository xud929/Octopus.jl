using Octopus, Statistics, Printf
import CUDA
src = read(joinpath(@__DIR__,"probe.jl"),String)
include_string(Main, first(split(src,"println(\"== time per turn")))   # the definitions only
for rep in 1:2, T in (rep == 1 ? (Float32,Float64) : (Float64,Float32)), (Ne,Np) in ((1_024_000,1_024_000),(2_560_000,1_024_000))
    a, b = beam(ele,Ne,T,1), beam(pro,Np,T,2)
    ip = StrongStrongCollision(:ip; poisson_solver=pic(128))
    t = StrongStrongTask((ip,),(ip,); policy=pol, diagnostics=StrongStrongDiagnostics(record_turn_times=true))
    execute!(t, a, b; turns=40)
    x = 1e3 .* turn_timings(t)
    @printf("rep %d %s Ne=%d  median turns 6-20 %.1f ms, 21-40 %.1f ms, min %.1f max %.1f\n", rep, T, Ne, median(x[6:20]), median(x[21:40]), minimum(x[6:end]), maximum(x[6:end])); flush(stdout)
    if rep == 1
        p = CUDA.@profile execute!(t, a, b; turns=5)
        d = p.device
        name = [n === missing ? "?" : replace(String(n), r"^julia_|_\d+$" => "") for n in d.name]
        tot = Dict{String,Tuple{Float64,Int}}()
        for (n,s,e) in zip(name,d.start,d.stop); v = get(tot,n,(0.0,0)); tot[n] = (v[1]+(e-s), v[2]+1); end
        all = sum(first,values(tot))
        println("   device busy per turn ", round(1e3*all/5;digits=1), " ms")
        for (n,(s,c)) in first(sort(collect(tot);by=x->-x[2][1]),12); @printf("   %6.2f ms %5d calls  %s\n", 1e3*s/5, c÷5, first(n,70)); end
        flush(stdout)
    end
    a = b = t = nothing; free!(nothing)
end
