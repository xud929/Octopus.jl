# Shared fixture of reviewer U5's probes. Works on the base and on the candidate tree.
using Octopus, Statistics, Printf, Random
import CUDA
const P = Octopus
const F = CUDA.cuFFT
const CC = parentmodule(CUDA.HandleCache)
CUDA.functional() || error("CUDA required")
const CAND = isdefined(P, :_cuda_pic_release_plans!)
const pol = CUDAExecutionPolicy()
const T0 = time()
ele = (q=-1.0, m=EMASS_EV, E=10.0e9, n=1.7203e11, s=(106.0e-6, 9.5e-6, 0.7e-2), d=5.5e-4, b=(0.55, 0.056))
pro = (q=1.0, m=PMASS_EV, E=275.0e9, n=0.6881e11, s=(95.0e-6, 8.5e-6, 6.0e-2), d=6.6e-4, b=(0.8, 0.072))
function beam(p, N, T, id)
    o = LinearOptics(; beta=(p.b..., p.s[3] / p.d))
    Beam(N, pol, T; optics=o, emit=p.s .^ 2 ./ o.twiss.beta, cutoff=5.0, rng_id=id, charge=p.q, mc2=p.m, E0=p.E, npart=p.n)
end
slicing(ns) = LongitudinalSlicing(; method=:normal_quantile, nslices=ns, center_position=:centroid)
pair(N, T=Float64) = (set_global_rng!(seed=123456789, method=:philox); (beam(ele, N, T, 1), beam(pro, N, T, 2)))
newtask(s; kw...) = (ip = StrongStrongCollision(:ip; poisson_solver=s); StrongStrongTask((ip,), (ip,); policy=pol, kw...))
snap(bs) = map(b -> map(Array, coordinate_arrays(b)), bs)
worst(a, b) = maximum(maximum(sqrt(sum(abs2, u .- v) / sum(abs2, v)) for (u, v) in zip(x, y)) for (x, y) in zip(a, b))
active() = length(F.idle_handles.active_handles)
idle() = sum(length, values(F.idle_handles.idle_handles); init=0)
workspaces(t) = [v for v in values(t.runtime_cache) if hasproperty(v, :mesh_green_cache)]
nplans(t) = CAND ? sum(w -> length(w.mesh_green_cache.plans), workspaces(t); init=0) : -1
smi() = (s = read(`nvidia-smi --query-compute-apps=pid,used_memory --format=csv,noheader,nounits`, String);
         m = match(Regex("(?m)^$(getpid()), *(\\d+)"), s); m === nothing ? -1 : parse(Int, m[1]))
println("# ", pathof(P), " candidate ", CAND, " julia ", VERSION, " CUDA ", pkgversion(CUDA), " ", CUDA.name(CUDA.device()),
        " pid ", getpid(), " load ", split(read("/proc/loadavg", String))[1]); flush(stdout)
