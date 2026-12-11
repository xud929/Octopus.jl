# O4 phase 2: CPU against CUDA at the class point (ElementTrackingBackendConsistencyContract, 3 turns, the
# real track! on both backends) for the implemented drift-kick body: fix unit FXR's grid (SET=grid, as
# probes/FXR/r12_class.jl) or every drift-kick regime row (SET=rows), both precisions, at the counts in
# CC_N (default 400,1024,2000,10000). Prints the worst coordinate of the rounding-class summary (ulps of
# scale), the class bound the tree declares, the contract's status and whether every particle survived.
using Octopus
const O = Octopus
mk(; angle = 0.1, k1 = 0.0, k2 = 0.0, nst = 3, order = 4, L = 1.0) =
    SBendSpec(L = L, angle = angle, k1 = k1, k2 = k2, nst = nst, integrator_order = order, bend_model = :drift_kick, bend_fringe = false)
set = get(ENV, "SET", "grid")
ns = parse.(Int, split(get(ENV, "CC_N", "400,1024,2000,10000"), ","))
function cases_for(T)
    cs = Any[]
    if set == "grid"
        for a in (0.03, 0.1, 0.3, 0.6, 1.2), nst in (1, 2, 3, 6), k1 in (-3.0, -1.0, -0.3, 0.0, 0.3, 1.0, 3.0)
            g = abs(k1 + a^2); hs = 1.0 / nst
            q = g * a * hs^3
            (q <= 0.25 && sqrt(g) * hs <= 1.0) || continue
            push!(cs, ("a $a nst $nst k1 $k1 q $(round(q; sigdigits=3))", O._cross_backend_in_precision(mk(angle = a, k1 = k1, nst = nst), T)))
        end
        for (a, nst, k2) in ((0.1, 3, 5.0), (0.1, 3, 20.0), (0.3, 1, 5.0), (0.6, 2, 20.0))
            push!(cs, ("a $a nst $nst k2 $k2", O._cross_backend_in_precision(mk(angle = a, k2 = k2, nst = nst), T)))
        end
    elseif set == "k2grid"
        for a in (0.03, 0.1, 0.3, 0.6, 1.2), nst in (1, 2, 3, 6), k2 in (-20.0, -5.0, 1.0, 5.0, 20.0, 50.0), k1 in (0.0, 1.0)
            g = abs(k1 + a^2); hs = 1.0 / nst
            (g * a * hs^3 <= 0.25 && sqrt(g) * hs <= 1.0) || continue
            push!(cs, ("a $a nst $nst k1 $k1 k2 $k2", O._cross_backend_in_precision(mk(angle = a, k1 = k1, k2 = k2, nst = nst), T)))
        end
    else
        for r in O._cross_backend_regime_instances(T)
            r.element isa O.AbstractElementSpec || continue
            op = compile_runtime(r.element)
            op isa O.LatticeMagnet && typeof(op).parameters[9] === :drift_kick || continue
            push!(cs, (r.label, r.element))
        end
    end
    return cs
end
for T in (Float64, Float32)
    cs = cases_for(T)
    println("CASES ", T, " ", length(cs))
    for (label, el) in cs, n in ns
        cls = O._cross_backend_rounding(compile_runtime(el))
        r = validate(ElementTrackingBackendConsistencyContract(; line=(el,), initial_rep=O._contract_default_initial_rep(n, T),
                     n_particles=n, turns=3, backend_a=CPUThreadsBackend, backend_b=CUDABackend))
        s = r.metrics[:rounding_class_summary]
        vals = [(m.captures[1], parse(Float64, m.captures[2])) for m in eachmatch(r"(\w+)=([0-9.]+)/u", s)]
        w = isempty(vals) ? ("-", NaN) : vals[argmax(last.(vals))]
        # survival: the CPU arm's own track of the same beam
        rep = O._contract_default_initial_rep(n, T)
        track!(rep, (compile_runtime(el),), 3; policy=CPUThreadsExecutionPolicy())
        alive = all(a -> all(isfinite, a), coordinate_arrays(rep))
        println(rpad(label, 60), rpad(T, 8), " n ", rpad(n, 6), " worst ", w[1], " ", w[2], "  bound ", O._cross_backend_bound(cls, T),
                " measured ", cls.measured, "  judged ", get(r.metrics, :rounding_class_judged, "-"), "  viol ",
                length(get(r.metrics, :rounding_class_violations, String[])), "  status ", r.status, "  alive ", alive)
    end
end
