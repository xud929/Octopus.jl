# DK: CPU against CUDA at the class point (ElementTrackingBackendConsistencyContract, as class_violation.jl), the
# class judged and its summary, for the drift-kick instances; N particles (default the gate's 2000), 3 turns.
using Octopus; const O = Octopus
import CUDA
const N = parse(Int, get(ENV, "DK_N", "2000"))
cases = [
 ("dk body faces 0.05 fint (triage)", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
 ("dk body no faces", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick)),
 ("dk body no fringe", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk nst 1", SBendSpec(L=1.0, angle=0.1, nst=1, bend_model=:drift_kick, bend_fringe=false)),
 ("dk order 4 nst 3", SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk angle 0.01", SBendSpec(L=1.0, angle=0.01, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk angle 1.2 nst 4", SBendSpec(L=1.0, angle=1.2, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk combined k1 0.3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk edge K0 = h/2 (curved multipole)", MultipoleSpec(L=1.0, h=0.1, kn=(0.05,), nst=4)),
]
only = get(ENV, "DK_ONLY", "")
for (label, spec) in cases, T in (Float64, Float32)
    isempty(only) || occursin(only, label) || continue
    el = O._cross_backend_in_precision(spec, T)
    r = validate(ElementTrackingBackendConsistencyContract(; line=(el,), initial_rep=O._contract_default_initial_rep(N, T),
                 n_particles=N, turns=3, backend_a=CPUThreadsBackend, backend_b=CUDABackend))
    println(rpad(label, 38), " ", rpad(string(T), 8), " judged=", r.metrics[:rounding_class_judged], " pass=", r.passed)
    println("    summary: ", r.metrics[:rounding_class_summary])
    v = get(r.metrics, :rounding_class_violations, String[])
    isempty(v) || println("    violations: ", v)
    flush(stdout)
end
