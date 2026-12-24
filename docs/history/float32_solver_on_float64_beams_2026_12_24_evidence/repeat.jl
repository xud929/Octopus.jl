# The PIC and soft-Gaussian turn times of `built.jl`, each task built anew five times, alternating the two solvers.
using Octopus, Statistics, Printf
import CUDA
include_string(Main, first(split(read(joinpath(@__DIR__,"probe.jl"),String),"println(\"== time per turn")))
for (name,F,kw) in (("pic128",PICPoissonSolver,(grid=(128,128),longitudinal_kick=true)),("gauss",GaussianPoissonSolver,(;longitudinal_kick=true))), N in (1_000_000,10_000_000)
    ms = Dict(Float64=>Float64[], Float32=>Float64[])
    for r in 1:5, T in (Float64,Float32)
        a, b = beam(ele,N,Float64,1), beam(pro,N,Float64,2)
        ip = StrongStrongCollision(:ip; poisson_solver=F{T}(;slicing=slicing(15),kw...))
        t = StrongStrongTask((ip,),(ip,); policy=pol, diagnostics=StrongStrongDiagnostics(record_turn_times=true))
        n = N > 2_000_000 ? 12 : 60
        execute!(t,a,b;turns=n); push!(ms[T],1e3*median(turn_timings(t)[end-2n÷3:end]))
        a = b = t = nothing; free!(nothing)
    end
    f(v) = join((@sprintf("%.0f",x) for x in v)," ")
    @printf("%-7s N=%9d  Float64 %6.0f ms (%s)   Float32 %6.0f ms (%s)   gain %.1f\n", name, N, median(ms[Float64]), f(ms[Float64]), median(ms[Float32]), f(ms[Float32]), median(ms[Float64])/median(ms[Float32])); flush(stdout)
end
