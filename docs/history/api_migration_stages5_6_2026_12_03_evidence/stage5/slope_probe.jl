# Stage 5B-3: the jitter of the per-turn allocation slope (the 2026-10-16 slope form, (@allocated f(9) -
# @allocated f(1)) / 8) of each route, five times per route, four worker threads and one, on the two lines of
# the cost testset; tells whether the explicit route's own slope is reproducible to the byte.
using Octopus
ref = ReferenceParticle(; charge=1.0, mc2=PMASS_EV, E0=275.0e9)
coords(n, s) = ntuple(k -> [s * 1.0e-4 * k * sin(0.37 * i + k) for i in 1:n], 6)
beam(n, s) = Beam(Phase6DRep(coords(n, s)...), CPUThreadsBackend; reference=ref, npart=1.0e10)
hetero = Tuple(ThinCrabCavitySpec{mod1(i, 8)}(394.0e6; strengthX=ntuple(_ -> 2.0e-3, mod1(i, 8)),
               strengthY=ntuple(_ -> 5.0e-4, mod1(i, 8)), phase=ntuple(_ -> 0.1, mod1(i, 8))) for i in 1:40)
large = Tuple(DriftSpec(L=0.01) for _ in 1:1024)
for threads in (4, 1), (name, elements) in (("hetero40", hetero), ("large1024", large))
    policy = CPUThreadsExecutionPolicy(threads=threads)
    lat = Lattice(BeamLine("SLOPE_" * name, elements...))
    task_d, task_e = TrackingTask(lat; policy=policy), TrackingTask(lat.line; policy=policy)
    bd, be = beam(8, 1.0), beam(8, 1.0)
    lat.beam = bd
    for _ in 1:3; execute!(task_d; turns=1); execute!(task_e, be; turns=1); end
    run_d(n) = execute!(task_d; turns=n)
    run_e(n) = execute!(task_e, be; turns=n)
    run_d(1); run_e(1)
    slope(f) = ((@allocated f(9)) - (@allocated f(1))) / 8
    sd = [slope(run_d) for _ in 1:5]; se = [slope(run_e) for _ in 1:5]
    cd = [@allocated(run_d(1)) for _ in 1:5]; ce = [@allocated(run_e(1)) for _ in 1:5]
    println("SLOPE threads=$(threads) $(name) default=$(sd) explicit=$(se) call_default=$(cd) call_explicit=$(ce)")
end
