# Stage 5 (plan 2.13, proof obligation 4.6): an interleaved in-process A/B of the default route
# (the lattice's attached beam, `execute!(task)`) against the explicit route (`execute!(task, beam)`),
# ABAB, REPS repetitions per arm, per-turn medians beside each arm's own range; the two arms start
# from equal beams and run the same turns, so their final coordinates must be bitwise equal.
#   numactl --cpunodebind=0 --membind=0 julia --project=. --threads=4 result/api_migration_2026_12_01/stage5/ab_probe.jl
using Octopus, Statistics, Printf
const REPS = 5
const ORDER = get(ENV, "OCTOPUS_AB_ORDER", "AB")
ref_p = ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9)
ref_e = ReferenceParticle(; charge=-1.0, mc2=EMASS_EV, E0=10.0e9)
coords(n, s) = ntuple(k -> [s * 1.0e-4 * k * sin(0.37 * i + k) for i in 1:n], 6)
beam(n, s, ref) = Beam(Phase6DRep(coords(n, s)...), CPUThreadsBackend; reference=ref, npart=1.0e10)
bytes(b) = [copy(a) for a in coordinate_arrays(b.rep)]
l6(beta, tune) = Linear6DSpec{Float64}(; beta1=beta, beta2=beta, alpha1=(0.0, 0.0, 0.0), alpha2=(0.0, 0.0, 0.0),
                                       dmu=2pi .* tune)
function arms(label, run_d, run_e, final_d, final_e, turns)
    for _ in 1:2; run_d(); run_e(); end                              # compile and warm both arms
    td, te = Float64[], Float64[]
    for _ in 1:REPS                       # ABAB, or BABA with OCTOPUS_AB_ORDER=BA (the order effect's control)
        if ORDER == "BA"
            push!(te, @elapsed(run_e()) / turns)
            push!(td, @elapsed(run_d()) / turns)
        else
            push!(td, @elapsed(run_d()) / turns)
            push!(te, @elapsed(run_e()) / turns)
        end
    end
    md, me = median(td), median(te)
    within = minimum(td) <= me <= maximum(td) && minimum(te) <= md <= maximum(te)
    @printf("AB %-22s default median %.4e s/turn [%.4e, %.4e]  explicit median %.4e s/turn [%.4e, %.4e]  ratio %.4f  medians_within_ranges=%s  final_bitwise_equal=%s\n",
            label, md, minimum(td), maximum(td), me, minimum(te), maximum(te), md / me, within, final_d() == final_e())
end
hetero = Tuple(ThinCrabCavitySpec{mod1(i, 8)}(394.0e6; strengthX=ntuple(_ -> 2.0e-3, mod1(i, 8)),
               strengthY=ntuple(_ -> 5.0e-4, mod1(i, 8)), phase=ntuple(_ -> 0.1, mod1(i, 8))) for i in 1:40)
large = Tuple(DriftSpec(L=0.01) for _ in 1:1024)
for (name, elements, n, turns) in (("hetero40 N=200000", hetero, 200_000, 10), ("large1024 N=20000", large, 20_000, 5))
    lat = Lattice(BeamLine("AB_" * first(split(name)), elements...))
    task_d, task_e = TrackingTask(lat), TrackingTask(lat.line)
    bd, be = beam(n, 1.0, ref_p), beam(n, 1.0, ref_p)
    lat.beam = bd
    arms(name, () -> execute!(task_d; turns=turns), () -> execute!(task_e, be; turns=turns),
         () -> bytes(bd), () -> bytes(be), turns)
end
ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
la = Lattice(BeamLine("AB_SS1", ip, l6((0.55, 0.056, 12.7), (0.08, 0.14, -0.069))))
lb = Lattice(BeamLine("AB_SS2", ip, l6((0.8, 0.072, 90.9), (0.228, 0.210, -0.01))))
ss_d, ss_e = StrongStrongTask(la, lb), StrongStrongTask(la.line, lb.line)
d1, d2 = beam(50_000, 1.0, ref_e), beam(50_000, 0.8, ref_p)
e1, e2 = beam(50_000, 1.0, ref_e), beam(50_000, 0.8, ref_p)
la.beam, lb.beam = d1, d2
arms("strong-strong N=50000", () -> execute!(ss_d; turns=5), () -> execute!(ss_e, e1, e2; turns=5),
     () -> (bytes(d1), bytes(d2)), () -> (bytes(e1), bytes(e2)), 5)
println("AB PROBE DONE threads=", Threads.nthreads(), " order=", ORDER)
