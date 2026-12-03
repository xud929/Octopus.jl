# Pair 5+6 correction batch, S5-4: the cost of the shared-observer refusal on the line shapes the suite's cost pins
# use. Second version: the per-call refusal (`_refuse_shared_placed_observers(task)`, two stored vectors) and the
# construction-time walk that fills them (`_placed_observers(line)`, once per task). The first version of the fix
# walked the lines per call (`_refuse_shared_placed_observers(task.line1, task.line2)`); its numbers are in
# pair56/s5_walk_cost_attempt1_per_execute.log and the record.
# Run: julia --project=. --threads=4 result/api_migration_2026_12_01/pair56/s5/walk_cost_probe.jl
using Octopus
println("pathof(Octopus) = ", pathof(Octopus), "; nthreads = ", Threads.nthreads())
l6(b, t) = Linear6DSpec{Float64}(; beta1=b, beta2=b, alpha1=(0.0, 0.0, 0.0), alpha2=(0.0, 0.0, 0.0), dmu=2pi .* t)
l6a, l6b = l6((0.55, 0.056, 12.7), (0.08, 0.14, -0.069)), l6((0.8, 0.072, 90.9), (0.228, 0.210, -0.01))
ip() = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
hetero = Tuple(ThinCrabCavitySpec{mod1(i, 8)}(394.0e6; strengthX=ntuple(_ -> 2.0e-3, mod1(i, 8)),
               strengthY=ntuple(_ -> 5.0e-4, mod1(i, 8)), phase=ntuple(_ -> 0.1, mod1(i, 8))) for i in 1:40)
large = Tuple(DriftSpec(L=0.01) for _ in 1:1024)
bpms(tag) = Tuple(ScheduledObserver(BPMObserver("walk_$(tag)_$(k)"; artifact=false)) for k in 1:4)
cases = (
    ("tuple, 40 crab cavities of 8 types (42 entries)", (ip(), hetero..., l6a), (ip(), hetero..., l6b)),
    ("tuple, 1024 drifts (1026 entries, the long-tuple path)", (ip(), large..., l6a), (ip(), large..., l6b)),
    ("lattice, 1024 drifts", Lattice(BeamLine("WALK_LA", ip(), large..., l6a)), Lattice(BeamLine("WALK_LB", ip(), large..., l6b))),
    ("lattice, 40 crab cavities and 4 BPMs per line", Lattice(BeamLine("WALK_OA", ip(), hetero..., bpms("a")..., l6a)),
                                                      Lattice(BeamLine("WALK_OB", ip(), hetero..., bpms("b")..., l6b))),
)
for (label, x, y) in cases
    t = StrongStrongTask(x, y)
    refuse() = Octopus._refuse_shared_placed_observers(t)
    walk() = (Octopus._placed_observers(t.line1), Octopus._placed_observers(t.line2))
    refuse(); refuse(); walk(); walk()
    rbytes = minimum(@allocated(refuse()) for _ in 1:5)
    rsecs = minimum(@elapsed(refuse()) for _ in 1:200)
    wbytes = minimum(@allocated(walk()) for _ in 1:5)
    wsecs = minimum(@elapsed(walk()) for _ in 1:200)
    println("WALK-COST case=\"", label, "\" entries=", length(t.line1), " placed=", map(length, t.placed_observers),
            " per_execute_refusal_bytes=", rbytes, " per_execute_refusal_min_seconds=", rsecs,
            " construction_walk_bytes=", wbytes, " construction_walk_min_seconds=", wsecs)
end
