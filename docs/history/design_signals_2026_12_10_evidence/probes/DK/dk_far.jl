# DK probe: each instance's CPU distance from its 256-bit evaluation, ulps of each coordinate's scale,
# Float64 and Float32, on the triage's point beam (first N particles), `turns` passes.
using Octopus; const O = Octopus
setprecision(BigFloat, 256)
const N = parse(Int, get(ENV, "DK_N", "2000"))
const TURNS = parse(Int, get(ENV, "DK_TURNS", "1"))
cpu = O._contract_policy(CPUThreadsBackend)
function far(spec, ::Type{T}; turns=TURNS) where {T}
    base = O._contract_default_initial_rep(N, T)
    el = O._cross_backend_in_precision(spec, T)
    a = Phase6DRep((copy(x) for x in coordinate_arrays(base))...)
    O._cross_backend_track!(a, el, cpu, turns)
    b = Phase6DRep((BigFloat.(x) for x in coordinate_arrays(base))...)
    O._cross_backend_track!(b, O._cross_backend_in_precision(el, BigFloat), cpu, turns)
    out = String[]
    for (k, (u, v)) in zip(O._COORDINATE_NAMES, zip(coordinate_arrays(a), coordinate_arrays(b)))
        k in (:x, :px, :y, :py, :z) || continue
        sc = maximum(abs, T.(v)); d = maximum(abs.(BigFloat.(u) .- v))
        push!(out, "$(k) $(round(Float64(d / eps(sc)); sigdigits=3))")
    end
    join(out, " ")
end
cases = [
 ("dk full (faces 0.05, fint)", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
 ("dk no faces", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick)),
 ("dk no fringe", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk nst 1", SBendSpec(L=1.0, angle=0.1, nst=1, bend_model=:drift_kick, bend_fringe=false)),
 ("dk nst 3 (hstep not 2^k)", SBendSpec(L=1.0, angle=0.1, nst=3, bend_model=:drift_kick, bend_fringe=false)),
 ("dk order 4 nst 4", SBendSpec(L=1.0, angle=0.1, nst=4, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk order 4 nst 3", SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk angle 0.01", SBendSpec(L=1.0, angle=0.01, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk angle 0.5", SBendSpec(L=1.0, angle=0.5, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk h != K0 (h 0.1, b0 0.12)", SBendSpec(L=1.0, h=0.1, b0=0.12, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk combined k1 0.3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk straight frame (h 0, b0 0.1)", SBendSpec(L=1.0, h=0.0, b0=0.1, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("exact same, full", SBendSpec(L=1.0, angle=0.1, nst=4, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
 ("exact no fringe", SBendSpec(L=1.0, angle=0.1, nst=4, bend_fringe=false)),
]
only = get(ENV, "DK_ONLY", "")
for (l, s) in cases
    isempty(only) || occursin(only, l) || continue
    for T in (Float64, Float32)
        println(rpad(l, 34), rpad(string(T), 8), far(s, T)); flush(stdout)
    end
end
