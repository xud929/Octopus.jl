# DK: the rewritten drift-kick body against the old one (the generic `track_particle`, reached by `invoke`) in
# 256 bits: the worst |new - old| per coordinate over the point's particles, relative to the coordinate's scale.
using Octopus; const O = Octopus
setprecision(BigFloat, 256)
# The versine series (crossover 0.125, truncated at u^8: a Float64-grade approximation) made exact in BigFloat, so
# the comparison sees the maps and not the series: both kernels call it (the old in every drift, the new in its design).
if get(ENV, "DK_EXACT_VERS", "1") == "1"
    @eval Octopus _curv_vers(h::BigFloat, L::BigFloat) = 2 * sin(h * L / 2)^2 / h
    @eval Octopus _curv_sin(h::BigFloat, L::BigFloat) = sin(h * L) / h
end
const N = 400
include(joinpath(@__DIR__, "old_loop.jl")); old(el, v) = old_track(el, v...)
function cmp(spec)
    el = compile_runtime(O._cross_backend_in_precision(spec, BigFloat))
    typeof(el).parameters[9] === :drift_kick || return "NOT the drift-kick route ($(typeof(el).parameters[9]))"
    base = O._contract_default_initial_rep(N, Float64)
    worst = zeros(6); sc = zeros(6)
    for i in 1:N
        v = Tuple(BigFloat(getfield(base, k)[i]) for k in (:x, :px, :y, :py, :z, :pz))
        a = el(v...); b = old(el, v)
        for k in 1:6
            worst[k] = max(worst[k], Float64(abs(a[k] - b[k])))
            sc[k] = max(sc[k], Float64(abs(b[k])))
        end
    end
    join(("$(n) $(round(worst[k] / max(sc[k], 1e-300); sigdigits=3))" for (k, n) in enumerate(("x", "px", "y", "py", "z", "pz"))), " ")
end
for (l, s) in [
 ("dk full", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
 ("dk nst 1", SBendSpec(L=1.0, angle=0.1, nst=1, bend_model=:drift_kick, bend_fringe=false)),
 ("dk nst 3", SBendSpec(L=1.0, angle=0.1, nst=3, bend_model=:drift_kick, bend_fringe=false)),
 ("dk order 4 nst 4", SBendSpec(L=1.0, angle=0.1, nst=4, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk order 4 nst 3", SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk angle 0.5", SBendSpec(L=1.0, angle=0.5, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk h != K0", SBendSpec(L=1.0, h=0.1, b0=0.12, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk combined k1 0.3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk combined order 4 k1 k2 skew", SBendSpec(L=1.0, angle=0.1, k1=0.3, k2=2.0, ks=(0.0, 0.05), nst=3, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
 ("ptc sbend_m4_n2", SBendSpec(L=1.1, h=0.18, b0=0.18, nst=2, integrator_order=4, bend_model=:drift_kick, bend_fringe=true)),
 ("curved multipole with k0", MultipoleSpec(L=0.5, h=0.05, kn=(0.04, 0.3), nst=4)),
]
    println(rpad(l, 34), cmp(s)); flush(stdout)
end
