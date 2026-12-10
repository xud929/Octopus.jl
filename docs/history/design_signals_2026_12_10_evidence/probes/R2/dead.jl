# R2: dead-beam instances inside the order-4 drift-kick regime: who kills (composed, plain, exact), and how the
# class contract reads CPU vs CPU on them.
include(joinpath(@__DIR__, "far.jl"))
dk(; L=1.0, angle=0.1, nst=3, order=4, model=:drift_kick, kw...) = SBendSpec(; L=L, angle=angle, nst=nst, integrator_order=order, bend_model=model, bend_fringe=false, kw...)
u0 = (1e-4, 1e-5, 0.0, 0.0, 0.0, 0.0)
for (lbl, kw) in (("a1.2 nst3 k2 10", (angle=1.2, k2=10.0)), ("a1.2 nst3 k2 30", (angle=1.2, k2=30.0)), ("a1.2 nst3 k2 100", (angle=1.2, k2=100.0)),
                  ("a0.6 nst1 k2 20", (angle=0.6, nst=1, k2=20.0)), ("a0.6 nst1 k2 50", (angle=0.6, nst=1, k2=50.0)),
                  ("a0.3 nst1 k2 100", (angle=0.3, nst=1, k2=100.0)), ("a0.1 nst3 k2 1000", (angle=0.1, k2=1000.0)),
                  ("a1.2 nst2 k3 2000", (angle=1.2, nst=2, kn=(0.0, 0.0, 0.0, 2000.0))))
    sd = dk(; kw...); se = dk(; model=:exact, kw...)
    op = compile_runtime(sd); ope = compile_runtime(se)
    c = O._cross_backend_rounding(op)
    println(rpad(lbl, 22), " route ", typeof(op).parameters[end], " q ", round(O._dk_design_term(op); sigdigits=3), " focus ", round(O._dk_step_focusing(op); sigdigits=3),
            " class ", c.measured ? "measured $(c.ulp_bound)" : "UNMEASURED",
            " | composed ", round.(op(u0...); sigdigits=3), " plain ", round.(plain(op)(u0...); sigdigits=3), " exact ", round.(ope(u0...); sigdigits=3))
end
# the contract on one dead instance, CPU against CPU (thread counts), 3 turns
for (lbl, sp) in (("a1.2 nst3 k2 100", dk(angle=1.2, k2=100.0)), ("a0.6 nst1 k2 50", dk(angle=0.6, nst=1, k2=50.0)))
    for T in (Float64,)
        el = O._cross_backend_in_precision(sp, T)
        r = validate(ElementTrackingBackendConsistencyContract(; line=(el,), initial_rep=O._contract_default_initial_rep(400, T),
                     n_particles=400, turns=3, backend_a=CPUThreadsBackend, backend_b=CPUThreadsBackend))
        println("CONTRACT ", lbl, " ", T, " status ", r.status, " judged ", get(r.metrics, :rounding_class_judged, "-"),
                " viol ", get(r.metrics, :rounding_class_violations, "-"), " summary ", get(r.metrics, :rounding_class_summary, "-"))
        println("   message: ", first(r.message, 600))
    end
end
