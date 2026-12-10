# the regime table's rows whose label matches ENV R12_ROWS (a regex): class, guard values, CPU-CUDA at every count
using Octopus
const O = Octopus
pat = Regex(get(ENV, "R12_ROWS", "Forest-Ruth|chord form"))
for T in (Float64, Float32)
    for r in O._cross_backend_regime_instances(T)
        occursin(pat, r.label) || continue
        el = r.element
        op = compile_runtime(el)
        cls = O._cross_backend_rounding(op)
        g = op isa O.LatticeMagnet && typeof(op).parameters[end] === :drift_kick ? (O._dk_design_term(op), O._dk_step_focusing(op)) : (NaN, NaN)
        println("ROW ", r.label, " | ", T, " | edge ", r.edge, " | route ", typeof(op).parameters[end], " | q ", g[1], " p ", g[2],
                " | measured ", cls.measured, " bound ", O._cross_backend_bound(cls, T), " | ", cls.regime)
        cls.measured || continue
        for n in (400, 1024, 2000, 10000)
            res = validate(ElementTrackingBackendConsistencyContract(; line=(el,), initial_rep=O._contract_default_initial_rep(n, T),
                           n_particles=n, turns=3, backend_a=CPUThreadsBackend, backend_b=CUDABackend))
            println("    n ", n, " judged ", res.metrics[:rounding_class_judged], " viol ", length(get(res.metrics, :rounding_class_violations, String[])),
                    "  ", first(res.metrics[:rounding_class_summary], 90))
        end
    end
end
