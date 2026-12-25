# Run each checkout from its own directory with julia --project=. --threads=4 compare.jl.
# Same 15-slice EIC case and 128-square PIC mesh as the 2026-12-24 timing.
using SHA, Statistics, Printf
include(joinpath(pwd(), "src", "Octopus.jl"))
using .Octopus
import CUDA
const O = Octopus
CUDA.functional() || error("CUDA required")
const pol = CUDAExecutionPolicy()
const ele = (q=-1.0, m=EMASS_EV, E=10.0e9, n=1.7203e11, s=(106.0e-6,9.5e-6,0.7e-2), d=5.5e-4, b=(0.55,0.056))
const pro = (q= 1.0, m=PMASS_EV, E=275.0e9, n=0.6881e11, s=(95.0e-6,8.5e-6,6.0e-2), d=6.6e-4, b=(0.8,0.072))
function beam(p, n, T, id)
    optics = LinearOptics(; beta=(p.b..., p.s[3]/p.d))
    Beam(n, pol, T; optics, emit=p.s.^2 ./ optics.twiss.beta, cutoff=5.0, rng_id=id,
         charge=p.q, mc2=p.m, E0=p.E, npart=p.n)
end
function digest(beams)
    ctx = SHA.SHA2_256_CTX()
    for b in beams, coord in coordinate_arrays(b.rep)
        SHA.update!(ctx, reinterpret(UInt8,Array(coord)))
    end
    bytes2hex(SHA.digest!(ctx))
end
function bench(n,T,family,ns)
    set_global_rng!(seed=123456789,method=:philox)
    pair = (beam(ele,n,T,1),beam(pro,n,T,2))
    sl = LongitudinalSlicing(;method=:normal_quantile,nslices=ns,center_position=:centroid)
    solver = family == :pic ? PICPoissonSolver{T}(; slicing=sl,grid=(128,128),longitudinal_kick=true) :
                              GaussianPoissonSolver{T}(; slicing=sl,longitudinal_kick=true)
    ip = StrongStrongCollision(:ip; poisson_solver=solver)
    task = StrongStrongTask((ip,),(ip,); policy=pol, diagnostics=StrongStrongDiagnostics(record_turn_times=true))
    audit = with_execution_audit(() -> execute!(task,pair...;turns=1))
    CUDA.synchronize()
    receipt = only(r.values for r in execution_receipts(audit) if r.consumer === :strong_strong_collision)
    @assert receipt.numeric_type === receipt.beam_type === T
    ordered = haskey(task.runtime_cache,(:collision_copies,T))
    step() = (execute!(task,pair...;turns=1); CUDA.synchronize())
    step()
    samples = [@timed step() for _ in 1:5]
    @printf("%s %s N=%d slices=%d ordered=%s host_bytes=%.0f ms=%.2f [%s] sha256=%s\n",
            family,T,n,ns,ordered,median(s.bytes for s in samples),1e3*median(s.time for s in samples),
            join((@sprintf("%.2f",1e3*s.time) for s in samples),","),digest(pair))
    flush(stdout)
end
println("Julia ",VERSION,", threads ",Threads.nthreads(),", GPU ",CUDA.name(CUDA.device()))
for file in ("collision_copy","interface","pic_cuda","gaussian_pic_cuda","spectral_cuda")
    println(file, " ",bytes2hex(sha256(read("src/tasks/strongstrong/"*file*".jl"))))
end
for family in (:gauss,:pic), T in (Float32,Float64), n in (100_000,1_000_000,10_000_000)
    bench(n,T,family,15)
    GC.gc()
    CUDA.reclaim()
end
