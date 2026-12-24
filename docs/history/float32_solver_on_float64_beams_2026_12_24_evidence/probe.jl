# Float32 against Float64 in one strong-strong collision: time, and the error of the kick beside the solver's own errors.
# Both beams and the solver run in one type here (the present rule), so the Float32 error is an upper bound for a mixed mode.
using Octopus, Statistics, Printf
import CUDA
const O = Octopus
CUDA.functional() || error("CUDA required")
const pol = CUDAExecutionPolicy()
ele = (q=-1.0, m=EMASS_EV, E=10.0e9, n=1.7203e11, s=(106.0e-6,9.5e-6,0.7e-2), d=5.5e-4, b=(0.55,0.056))
pro = (q= 1.0, m=PMASS_EV, E=275.0e9, n=0.6881e11, s=(95.0e-6,8.5e-6,6.0e-2), d=6.6e-4, b=(0.8,0.072))
optics(p) = LinearOptics(; beta=(p.b..., p.s[3]/p.d))
function beam(p, N, T, id)
    o = optics(p)
    Beam(N, pol, T; optics=o, emit=p.s.^2 ./ o.twiss.beta, cutoff=5.0, rng_id=id, charge=p.q, mc2=p.m, E0=p.E, npart=p.n)
end
slicing(ns) = LongitudinalSlicing(; method=:normal_quantile, nslices=ns, center_position=:centroid)
pic(g, ns=15) = PICPoissonSolver(; slicing=slicing(ns), grid=(g,g), deposit_method=:CIC, green_type=:integrated,
                                 green_cache=true, longitudinal_kick=true)
gau(ns=15) = GaussianPoissonSolver(; slicing=slicing(ns), longitudinal_kick=true)
free!(x) = (GC.gc(); CUDA.reclaim(); x)

println("== time per turn, collision only, 15 slices, ", CUDA.name(CUDA.device()))
for (Ne,Np) in ((256_000,256_000),(1_024_000,1_024_000),(2_560_000,1_024_000)), (name,mk) in (("pic128",()->pic(128)),("pic256",()->pic(256)),("gauss",()->gau()))
    ms = Float64[]
    for T in (Float64,Float32)
        a, b = beam(ele,Ne,T,1), beam(pro,Np,T,2)
        ip = StrongStrongCollision(:ip; poisson_solver=mk())
        t = StrongStrongTask((ip,),(ip,); policy=pol, diagnostics=StrongStrongDiagnostics(record_turn_times=true))
        execute!(t, a, b; turns=25)
        push!(ms, 1e3*median(turn_timings(t)[6:end]))
        a = b = t = nothing; free!(nothing)
    end
    @printf("%-7s Ne=%8d Np=%8d  F64 %8.2f ms  F32 %8.2f ms  ratio %.2f\n", name, Ne, Np, ms[1], ms[2], ms[1]/ms[2]); flush(stdout)
end

println("== kick error, relative to the rms kick of that plane; particles start with px = py = pz = 0")
function start(p, N, id)
    c = map(Array, coordinate_arrays(beam(p,N,Float64,id).rep)); foreach(k -> fill!(c[k],0.0), (2,4,6)); c
end
function kicks(ca, cb, T, solver)
    a, b = beam(ele,length(ca[1]),T,1), beam(pro,length(cb[1]),T,2)
    for (bm,c) in ((a,ca),(b,cb)), k in 1:6; copyto!(coordinate_arrays(bm.rep)[k], T.(c[k])); end
    ip = StrongStrongCollision(:ip; poisson_solver=solver)
    execute!(StrongStrongTask((ip,),(ip,); policy=pol), a, b; turns=1)
    out = map(bm -> map(k -> Float64.(Array(coordinate_arrays(bm.rep)[k])), (2,4,6)), (a,b))
    free!(nothing); out
end
rms(x) = sqrt(mean(abs2,x))
row(tag, u, v) = (@printf("  %-44s", tag); for w in 1:2, k in 1:3; d = u[w][k] .- v[w][k]; @printf(" %8.1e/%-8.1e", rms(d)/rms(v[w][k]), maximum(abs,d)/rms(v[w][k])); end; println(); flush(stdout))
println("  rms/max over particles, planes px, py, pz of the electrons then of the protons")
for N in (256_000,1_024_000)
    ca, cb = start(ele,N,1), start(pro,N,2)
    ca2, cb2 = start(ele,N,11), start(pro,N,12)
    println(" N = ",N)
    f = Dict((g,T) => kicks(ca,cb,T,pic(g)) for g in (128,256), T in (Float64,Float32))
    for g in (128,256)
        row("PIC grid $g: Float32 - Float64", f[(g,Float32)], f[(g,Float64)])
        row("PIC grid $g: Float32 - Float32 again", kicks(ca,cb,Float32,pic(g)), f[(g,Float32)])
        # Same field particles, another sample of the opposing beam.
        e2, p2 = kicks(ca,cb2,Float64,pic(g))[1], kicks(ca2,cb,Float64,pic(g))[2]
        row("PIC grid $g: another sample of the source", (e2,p2), f[(g,Float64)])
    end
    row("PIC grid 128 - grid 256, Float64", f[(128,Float64)], f[(256,Float64)])
    row("PIC 15 - 31 slices, grid 128, Float64", f[(128,Float64)], kicks(ca,cb,Float64,pic(128,31)))
    G = kicks(ca,cb,Float64,gau())
    row("Gaussian: Float32 - Float64", kicks(ca,cb,Float32,gau()), G)
end
