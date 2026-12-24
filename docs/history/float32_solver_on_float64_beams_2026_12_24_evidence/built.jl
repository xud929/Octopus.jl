# The implementation: CPU result against the all-Float32 collision of converted beams, CUDA time and error.
using Octopus, Statistics, Printf
import CUDA
const O = Octopus
include_string(Main, first(split(read(joinpath(@__DIR__,"probe.jl"),String),"println(\"== time per turn")))
rms(x) = sqrt(mean(abs2,x))
arrs(b) = coordinate_arrays(b.rep)
const CP = CPUThreadsExecutionPolicy()
host(b) = Beam(Phase6DRep(map(Array,arrs(b))...), CPUThreadsBackend; charge=b.reference.charge, mc2=b.reference.mc2, E0=b.reference.E0, npart=b.npart)
to32(b) = Beam(Phase6DRep(map(a->Float32.(a),arrs(b))...), CPUThreadsBackend; charge=b.reference.charge, mc2=b.reference.mc2, E0=b.reference.E0, npart=b.npart)
kwp = (slicing=slicing(5), grid=(64,64), longitudinal_kick=true)
kws = (; slicing=slicing(5))
println("== CPU, bitwise: beam + (Float32 after - Float32 before)")
for (F,kw) in ((PICPoissonSolver,kwp),(GaussianPICPoissonSolver,kwp),(SpectralPoissonSolver,(slicing=slicing(5),grid=(64,64))),
               (GaussianPoissonSolver,kws),(GaussianPoissonSolver,(;kws...,virtual_drift=:exact)))
    a0, b0 = host(beam(ele,20_000,Float64,1)), host(beam(pro,20_000,Float64,2))
    a, b = host(a0), host(b0); a32, b32 = to32(a0), to32(b0); s32 = map(x->map(copy,arrs(x)),(a32,b32))
    if !O._collision_reads_pz(F{Float32}(;kw...)); fill!(a32.rep.pz,0); fill!(b32.rep.pz,0); fill!(s32[1][6],0); fill!(s32[2][6],0); end
    l = collide!(F{Float32}(;kw...),a,b,CPUThreadsBackend); l32 = collide!(F{Float32}(;kw...),a32,b32,CPUThreadsBackend)
    same = all(arrs(x)[k] == arrs(x0)[k] .+ Float64.(arrs(y)[k] .- s[k]) for (x,x0,y,s) in ((a,a0,a32,s32[1]),(b,b0,b32,s32[2])) for k in 1:6)
    println(rpad(nameof(F),26), " bitwise ", same, "  luminosity ", typeof(l), " equal ", l == l32, "  kicked ", arrs(a)[2] != arrs(a0)[2])
end
println("== CUDA, one task of two lines, 15 slices")
for N in (1_000_000,10_000_000), (name,F,kw) in (("pic128",PICPoissonSolver,(grid=(128,128),longitudinal_kick=true)),("gauss",GaussianPoissonSolver,(;longitudinal_kick=true)))
    out = Any[]
    for T in (Float64,Float32)
        a, b = beam(ele,N,Float64,1), beam(pro,N,Float64,2); h = map(x->map(Array,arrs(x)),(a,b))
        ip = StrongStrongCollision(:ip; poisson_solver=F{T}(;slicing=slicing(15),kw...))
        t = StrongStrongTask((ip,),(ip,); policy=pol, diagnostics=StrongStrongDiagnostics(record_turn_times=true))
        execute!(t,a,b;turns=1); k = map((x,x0)->map((u,v)->Array(u).-v,arrs(x),x0),(a,b),h)
        execute!(t,a,b;turns=12)
        push!(out,(k,1e3*median(turn_timings(t)[end-7:end])))
        a = b = t = nothing; free!(nothing)
    end
    @printf("%-7s N=%9d  Float64 solver %7.1f ms   Float32 solver %7.1f ms   error px,py,pz e: %.1e %.1e %.1e  p: %.1e %.1e %.1e\n", name, N, out[1][2], out[2][2],
            (rms(out[2][1][w][j].-out[1][1][w][j])/rms(out[1][1][w][j]) for w in 1:2 for j in (2,4,6))...)
    flush(stdout)
end
