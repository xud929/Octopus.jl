# Stage 5 close (plan 4.12 re-walk): a CUDA beam attached and resolved on each task family, the default
# route against the explicit one on equal beams, bitwise; the storage admission on device arrays.
#   julia --project=. --threads=4 result/api_migration_2026_12_01/stage5/cuda_probe.jl
using Octopus
const CU = Octopus.CUDA
Octopus._HAS_CUDA && CU.functional() || (println("CUDA-PROBE SKIPPED: no functional CUDA device"); exit(0))
ref_p = ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9)
ref_e = ReferenceParticle(; charge=-1.0, mc2=EMASS_EV, E0=10.0e9)
coords(n, s) = ntuple(k -> [s * 1.0e-4 * k * sin(0.37 * i + k) for i in 1:n], 6)
gbeam(n, s, ref) = Beam(Phase6DRep(map(CU.CuArray, coords(n, s))...), CUDABackend; reference=ref, npart=1.0e10)
host(b) = [Array(a) for a in coordinate_arrays(b.rep)]
l6(beta, tune) = Linear6DSpec{Float64}(; beta1=beta, beta2=beta, alpha1=(0.0, 0.0, 0.0), alpha2=(0.0, 0.0, 0.0),
                                       dmu=2pi .* tune)
# Tracking: a weak-strong line, the attached beam against an explicit equal one.
strong = GaussianStrongBeamSpec(; charge=-1.0, npart=1.7e11, beta=(0.55, 0.056), sigma=(1.0e-3, 5.0e-4), ns=3, sigz=0.01)
lat = Lattice(BeamLine("CUDA_WS", l6((0.55, 0.056, 12.7), (0.08, 0.14, -0.069)), strong))
bd, be = gbeam(4096, 1.0, ref_p), gbeam(4096, 1.0, ref_p)
lat.beam = bd
r = execute!(TrackingTask(lat); turns=5)
execute!(TrackingTask(lat.line), be; turns=5)
println("CUDA-PROBE tracking attached_returned_same=", r === bd, " bitwise_equal=", host(bd) == host(be),
        " storage=", typeof(bd.rep.x))
# Strong-strong: both slots attached against two explicit beams.
ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
la = Lattice(BeamLine("CUDA_SS1", ip, l6((0.55, 0.056, 12.7), (0.08, 0.14, -0.069))))
lb = Lattice(BeamLine("CUDA_SS2", ip, l6((0.8, 0.072, 90.9), (0.228, 0.210, -0.01))))
d1, d2 = gbeam(4096, 1.0, ref_e), gbeam(4096, 0.8, ref_p)
e1, e2 = gbeam(4096, 1.0, ref_e), gbeam(4096, 0.8, ref_p)
la.beam, lb.beam = d1, d2
rr = execute!(StrongStrongTask(la, lb); turns=3)
execute!(StrongStrongTask(la.line, lb.line), e1, e2; turns=3)
println("CUDA-PROBE strong-strong attached_returned_same=", rr === (d1, d2), " bitwise_equal=",
        host(d1) == host(e1) && host(d2) == host(e2))
# Shared device storage between the two slots is refused before anything moves.
v1 = Beam(Phase6DRep(map(a -> view(a, 1:2048), coordinate_arrays(e1.rep))...), CUDABackend; reference=ref_e, npart=1.0e10)
v2 = Beam(Phase6DRep(map(a -> view(a, 2049:4096), coordinate_arrays(e1.rep))...), CUDABackend; reference=ref_p, npart=1.0e10)
before = host(e1)
msg = try execute!(StrongStrongTask(la.line, lb.line), v1, v2; turns=1); "ACCEPTED" catch err; sprint(showerror, err) end
println("CUDA-PROBE shared device storage refused=", occursin("share coordinate storage", msg), " untouched=", host(e1) == before)
println("CUDA-PROBE admission empty=", isempty(Octopus._ADMITTED_STORAGE) && isempty(Octopus._RESOLVED_LATTICES))
println("CUDA-PROBE DONE")
