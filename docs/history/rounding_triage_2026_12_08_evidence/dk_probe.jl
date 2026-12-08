# Localize the drift-kick body's distance from exact: variants of the backlog instance, 1 pass, 2000 particles.
using Octopus; const O = Octopus
setprecision(BigFloat, 256)
N = 2000
base = O._contract_default_initial_rep(N, Float64)
cpu = O._contract_policy(CPUThreadsBackend)
function far(spec; turns=1)
    a = Phase6DRep((copy(x) for x in coordinate_arrays(base))...)
    O._cross_backend_track!(a, spec, cpu, turns)
    b = Phase6DRep((BigFloat.(x) for x in coordinate_arrays(base))...)
    O._cross_backend_track!(b, O._cross_backend_in_precision(spec, BigFloat), cpu, turns)
    out = String[]
    for (k, (u, v)) in zip(O._COORDINATE_NAMES, zip(coordinate_arrays(a), coordinate_arrays(b)))
        sc = maximum(abs, Float64.(v)); d = maximum(abs.(BigFloat.(u) .- v))
        push!(out, "$(k) $(round(Float64(d / eps(sc)); sigdigits=3))")
    end
    join(out, " ")
end
for (l, s) in [("dk full", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
               ("dk no faces/fint", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick)),
               ("dk faces only", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05)),
               ("dk fint only", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, fint1=0.5, hgap1=0.02)),
               ("dk no fringe", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, bend_fringe=false)),
               ("dk nst 1", SBendSpec(L=1.0, angle=0.1, nst=1, bend_model=:drift_kick, bend_fringe=false)),
               ("exact same, full", SBendSpec(L=1.0, angle=0.1, nst=4, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
               ("exact no fringe", SBendSpec(L=1.0, angle=0.1, nst=4, bend_fringe=false))]
    println(rpad(l, 20), far(s))
end
