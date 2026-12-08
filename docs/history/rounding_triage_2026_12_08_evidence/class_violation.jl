# Reproduction: the element contract judges these instances' classes at their point and finds them violated.
using Octopus
for (label, spec, T) in (("drift-kick body, faces 0.05, fint", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02), Float64),
                         ("drift-kick body, faces 0.05, fint", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02), Float32),
                         ("drift-kick body, no faces", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick), Float64),
                         ("sbend angle 1e-5", SBendSpec(L=0.5, angle=1.0e-5), Float32))
    el = Octopus._cross_backend_in_precision(spec, T)
    r = validate(ElementTrackingBackendConsistencyContract(; line=(el,), initial_rep=Octopus._contract_default_initial_rep(2000, T),
                 n_particles=2000, turns=3, backend_a=CPUThreadsBackend, backend_b=CUDABackend))
    println(rpad(label, 40), " ", T, " judged=", r.metrics[:rounding_class_judged], " regime=", r.metrics[:rounding_class_regime])
    println("    summary: ", r.metrics[:rounding_class_summary])
    println("    violations: ", get(r.metrics, :rounding_class_violations, String[]))
end
