# R1-2: CPU against CUDA at the class point (ElementTrackingBackendConsistencyContract, 3 turns) for the
# order-4 drift-kick body with and without a gradient; prints the worst coordinate of the summary.
using Octopus
const O = Octopus
mk(; angle = 0.1, k1 = 0.0, k2 = 0.0, nst = 3, order = 4, L = 1.0) =
    SBendSpec(L = L, angle = angle, k1 = k1, k2 = k2, nst = nst, integrator_order = order, bend_model = :drift_kick, bend_fringe = false)
set = get(ENV, "R12_SET", "grad")
cases = Any[]
if set == "grad"
    for k1 in (0.03, 0.1, 0.3, 1.0, 3.0, -1.0); push!(cases, ("o4 nst3 angle 0.1 k1 $k1", mk(k1 = k1))); end
    for nst in (1, 2, 6); push!(cases, ("o4 nst$nst angle 0.1 k1 1.0", mk(k1 = 1.0, nst = nst))); end
    push!(cases, ("o4 nst1 angle 0.3 k1 1.0", mk(angle = 0.3, k1 = 1.0, nst = 1)))
    push!(cases, ("o4 nst1 angle 0.5 k1 0.3", mk(angle = 0.5, k1 = 0.3, nst = 1)))
    push!(cases, ("o4 nst3 angle 0.1 k2 5", mk(k2 = 5.0)))
elseif set == "dip"
    for a in (0.3, 0.6, 1.0, 1.2); push!(cases, ("o4 nst1 angle $a k1 0", mk(angle = a, nst = 1))); end
    push!(cases, ("o4 nst3 angle 0.3 k1 0", mk(angle = 0.3, nst = 3)))
    push!(cases, ("o4 nst2 angle 1.2 k1 0", mk(angle = 1.2, nst = 2)))
elseif set == "grid"
    Q = parse(Float64, get(ENV, "R12_Q", "0.25"))
    for a in (0.03, 0.1, 0.3, 0.6, 1.2), nst in (1, 2, 3, 6), k1 in (-3.0, -1.0, -0.3, 0.0, 0.3, 1.0, 3.0)
        g = abs(k1 + a^2); hs = 1.0 / nst
        q = g * a * hs^3
        (q <= Q && sqrt(g) * hs <= 1.0) || continue
        push!(cases, ("a $a nst $nst k1 $k1 q $(round(q; sigdigits=3))", mk(angle = a, k1 = k1, nst = nst)))
    end
    for (a, nst, k2) in ((0.1, 3, 5.0), (0.1, 3, 20.0), (0.3, 1, 5.0), (0.6, 2, 20.0))
        push!(cases, ("a $a nst $nst k2 $k2", mk(angle = a, k2 = k2, nst = nst)))
    end
else
    for s in split(set, ";"); push!(cases, (s, eval(Meta.parse(s)))); end
end
println("CASES ", length(cases))
ns = parse.(Int, split(get(ENV, "R12_N", "2000"), ","))
for (label, spec) in cases, T in (Float64, Float32), n in ns
    el = O._cross_backend_in_precision(spec, T)
    r = validate(ElementTrackingBackendConsistencyContract(; line=(el,), initial_rep=O._contract_default_initial_rep(n, T),
                 n_particles=n, turns=3, backend_a=CPUThreadsBackend, backend_b=CUDABackend))
    s = r.metrics[:rounding_class_summary]
    vals = [(m.captures[1], parse(Float64, m.captures[2])) for m in eachmatch(r"(\w+)=([0-9.]+)/u", s)]
    w = isempty(vals) ? ("-", NaN) : vals[argmax(last.(vals))]
    b = match(r"bound=(\d+)", s)
    println(rpad(label, 40), rpad(T, 8), " n ", rpad(n, 6), " worst ", w[1], " ", w[2], "  bound ", b === nothing ? "-" : b.captures[1],
            "  judged ", r.metrics[:rounding_class_judged], "  viol ", length(get(r.metrics, :rounding_class_violations, String[])),
            "  [", s, "]")
end
