using Octopus
const O = Octopus
cases = [
 ("dk k1 0.3 o4 nst3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, bend_model=:drift_kick)),
 ("dk k1 1.0 o4 nst3", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
 ("dk o4 nst1 angle 0.3", SBendSpec(L=1.0, angle=0.3, nst=1, integrator_order=4, bend_model=:drift_kick)),
 ("dk o4 nst1 angle 0.3 faces", SBendSpec(L=1.0, angle=0.3, nst=1, integrator_order=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
 ("dk angle 1e-9 faces 0.05", SBendSpec(L=0.5, angle=1.0e-9, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
 ("dk angle 1e-5 nst4", SBendSpec(L=0.5, angle=1.0e-5, nst=4, bend_model=:drift_kick)),
 ("exact quad b0 0.01 o4", QuadrupoleSpec(L=0.4, k1=1.7, b0=0.01, nst=4, integrator_order=4)),
 ("exact h0.3 b0 -0.14 L0.5", SBendSpec(L=0.5, h=0.3, b0=-0.14)),
]
for (label, spec) in cases, T in (Float64, Float32)
    el = O._cross_backend_in_precision(spec, T)
    r = validate(ElementTrackingBackendConsistencyContract(; line=(el,), initial_rep=O._contract_default_initial_rep(2000, T),
                 n_particles=2000, turns=3, backend_a=CPUThreadsBackend, backend_b=CUDABackend))
    println(rpad(label, 30), " ", T, " judged=", r.metrics[:rounding_class_judged], " regime=", r.metrics[:rounding_class_regime])
    println("    summary: ", r.metrics[:rounding_class_summary])
    println("    violations: ", get(r.metrics, :rounding_class_violations, String[]))
end
