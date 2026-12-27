# Compare two bend step counts on a double-bend achromat with RF.
# Run from the repository root with julia --project=. examples/ring_integration.jl
# Each comparison starts both bare maps from the same off-axis particles.
# The script prints survivor counts, first losses and fractional tune shifts.
if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus

config = (angle=0.6, order=2, steps=(1, 4), turns=1000)
analysis = RingIntegrationAnalysis(turns=config.turns)
particles = Phase6DRep([1e-4, -1e-4], zeros(2), [8e-5, -8e-5], zeros(2), zeros(2), zeros(2))
qd = QuadrupoleSpec(L=0.25, k1=-1.1, nst=4, integrator_order=4)
qf = QuadrupoleSpec(L=0.35, k1=1.5, nst=4, integrator_order=4)
d = DriftSpec(L=0.6)
rf = ThinRFCavitySpec(400e6; strength=0.02, reference=ReferenceParticle(:proton; E0=3e9))

for n in config.steps
    b = SBendSpec(L=1.0, angle=config.angle, nst=n, integrator_order=config.order, bend_model=:drift_kick)
    line = BeamLine("DBA", qd, d, b, d, qf, d, b, d, qd, rf)
    result = analyze(analysis, line, particles)
    println("Steps per bend = ", first(result.bends).nst, ", turns = ", only(configuration_report(result)).resolved)
    for (name, arm) in (("drift-kick", result.candidate), ("exact dipole", result.reference))
        println("  ", name, " survivors = ", arm.survivors, "/", result.particles,
                ", first loss = ", something(arm.first_loss, "none"), ", tunes = ", arm.tune_status)
    end
    if result.tune_shift !== nothing
        # The RF assignment is heuristic. Examine the returned optics near mode crossings.
        println("  Fractional tune shifts (heuristic RF labels) = ", result.tune_shift ./ (2pi))
    end
end
