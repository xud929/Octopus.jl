# O4 phase 1: the full-kick body is the old map in exact arithmetic. In 256 bits, on instances not chosen to
# fit (L < 0, both orders, the route window's edges |h - K0| = |h|/2, K0 = h, a curved quadrupole, a curved
# multipole through the curved potential, k2 content, a skew gradient), the new body (its design formed in
# BigFloat on the same element) against the base kernel (53aa7dc's `:drift_kick` body) over 64 particles of the
# point's beam, one pass and three turns; max |new - old| over each coordinate's scale (relative, not ulps).
include(joinpath(@__DIR__, "fk_lib.jl"))
sb(; kw...) = SBendSpec(; bend_model = :drift_kick, bend_fringe = false, kw...)
cases = [
    ("o2 angle 0.1 nst 4", sb(L = 1.0, angle = 0.1, nst = 4)),
    ("o4 angle 0.1 nst 3 k1 1", sb(L = 1.0, angle = 0.1, k1 = 1.0, nst = 3, integrator_order = 4)),
    ("o2 angle 0.1 nst 3 k1 1", sb(L = 1.0, angle = 0.1, k1 = 1.0, nst = 3)),
    ("o4 L -1 angle 0.1 k1 1", sb(L = -1.0, angle = 0.1, k1 = 1.0, nst = 3, integrator_order = 4)),
    ("o2 L -1 angle 0.1 k1 1", sb(L = -1.0, angle = 0.1, k1 = 1.0, nst = 3)),
    ("o4 L -0.7 h 0.3 K0 0.15 (edge)", sb(L = -0.7, h = 0.3, b0 = 0.0, kn = (0.15,), nst = 2, integrator_order = 4)),
    ("o4 K0 = h/2 window edge", sb(L = 1.0, h = 0.2, kn = (0.1, 0.5), nst = 3, integrator_order = 4)),
    ("o4 K0 = 3h/2 window edge", sb(L = 1.0, h = 0.2, kn = (0.3, 0.5), nst = 3, integrator_order = 4)),
    ("o2 K0 = 3h/2 window edge", sb(L = 1.0, h = 0.2, kn = (0.3,), nst = 3)),
    ("o4 K0 = h angle 1.2 nst 6 k1 3", sb(L = 1.0, angle = 1.2, k1 = 3.0, nst = 6, integrator_order = 4)),
    ("o4 curved quad angle 0.3 k1 -1", sb(L = 1.0, angle = 0.3, k1 = -1.0, nst = 2, integrator_order = 4)),
    ("o4 curved multipole h 0.1 kn (0.1,1,5)", MultipoleSpec(L = 1.0, h = 0.1, kn = (0.1, 1.0, 5.0), nst = 3, integrator_order = 4)),
    ("o2 curved multipole h 0.1 kn (0.05,)", MultipoleSpec(L = 1.0, h = 0.1, kn = (0.05,), nst = 4)),
    ("o4 k2 20 angle 0.6 nst 2", sb(L = 1.0, angle = 0.6, k2 = 20.0, nst = 2, integrator_order = 4)),
    ("o4 skew k1s 1 angle 0.3", sb(L = 1.0, angle = 0.3, k1s = 1.0, nst = 3, integrator_order = 4)),
    ("o4 pure dipole 0.6 rad/step", sb(L = 1.0, angle = 1.2, nst = 2, integrator_order = 4)),
    ("o4 faces + fringe angle 0.1 k1 1", SBendSpec(L = 1.0, angle = 0.1, k1 = 1.0, nst = 3, integrator_order = 4, bend_model = :drift_kick,
                                                    e1 = 0.05, e2 = 0.03, fint1 = 0.5, hgap1 = 0.02)),
]
vin = beam(64, BigFloat)
println("same map in 256 bits: max |new - old| / scale per coordinate (x px y py z pz); zd = z as a departure too")
for (lbl, spec) in cases
    eB = compile_runtime(O._cross_backend_in_precision(spec, BigFloat))
    @assert _bend(eB) === :drift_kick (lbl, _bend(eB))
    des = design_full(eB)
    for turns in (1, 3)
        ref = [trk(eB, v, turns) for v in vin]
        r = Dict{Bool,Vector{Float64}}()
        for zd in (false, true)
            zdr = get(ENV, "ZD2", "0") == "1" ? dk_drift_zd2 : dk_drift_zd
            out = [trk((a...) -> body_fk(eB, des, a...; zdep = zd, zdrift = zdr), v, turns) for v in vin]
            r[zd] = map(1:6) do k
                s = maximum(i -> abs(ref[i][k]), eachindex(ref))
                Float64(maximum(i -> abs(out[i][k] - ref[i][k]), eachindex(ref)) / (s == 0 ? 1 : s))
            end
        end
        println(rpad(lbl, 40), " turns $turns  fk [", join(round.(r[false]; sigdigits = 2), " "), "]  zd [",
                join(round.(r[true]; sigdigits = 2), " "), "]  P_end ", round(Float64(des[2]); sigdigits = 3),
                " X_end ", round(Float64(des[3]); sigdigits = 3), " Z_end ", round(Float64(des[4]); sigdigits = 3))
    end
end
