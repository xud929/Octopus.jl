# O4 phase 1 diagnosis: what is left in the full-kick body. Per instance (Float64, 400 particles): the distance
# from the 256-bit result after 1, 2, 3 turns for old / fk / the :exact twin / the plain body (BEND = false over
# the same compiled fields: the 76e8c4a body), the design's (P_end, X_end, Z_end), the scales, and the largest
# intermediate departures |xi|, |u| inside a step of the full-kick body against the final scales.
include(joinpath(@__DIR__, "fk_lib.jl"))
using Printf
plain(op) = (P = typeof(op).parameters; O.LatticeMagnet{P[1],P[2],P[3],P[4],P[5],P[6],P[7],P[8],false}((getfield(op, f) for f in fieldnames(typeof(op)))...))
mk(; angle = 0.1, k1 = 0.0, nst = 3, order = 4, L = 1.0, model = :drift_kick) =
    SBendSpec(L = L, angle = angle, k1 = k1, nst = nst, integrator_order = order, bend_model = model, bend_fringe = false)
T = Float64
for (lbl, kw) in (("o2 a 1.2 nst 6 k1 3", (angle = 1.2, k1 = 3.0, nst = 6, order = 2)),
                  ("o4 a 1.2 nst 6 k1 3", (angle = 1.2, k1 = 3.0, nst = 6)),
                  ("o4 a 0.1 nst 3 k1 1", (angle = 0.1, k1 = 1.0, nst = 3)),
                  ("o4 a 0.3 nst 3 k1 1", (angle = 0.3, k1 = 1.0, nst = 3)),
                  ("o4 a 1.2 nst 2 k1 0", (angle = 1.2, k1 = 0.0, nst = 2)))
    spec = mk(; kw...)
    e, eB = instance(spec, T)
    ex, exB = instance(mk(; kw..., model = :exact), T)
    des = design_full(eB); desT = design_in(des, T)
    vin = beam(400, T)
    println("== ", lbl, "  P_end ", Float64(des[2]), " X_end ", Float64(des[3]), " Z_end ", Float64(des[4]))
    for turns in 1:3
        ref = Vector{Any}(undef, 400); refx = Vector{Any}(undef, 400)
        Threads.@threads for i in 1:400
            ref[i] = trk(eB, big.(vin[i]), turns); refx[i] = trk(exB, big.(vin[i]), turns)
        end
        sc = [maximum(i -> abs(Float64(ref[i][k])), 1:400) for k in 1:6]
        r(f, rr) = (d = dist([trk(f, v, turns) for v in vin], rr, T); @sprintf("%s %.4g", NAMES[argmax(d)], maximum(d)))
        println("  turns $turns  scale x ", @sprintf("%.3g", sc[1]), " px ", @sprintf("%.3g", sc[2]), " z ", @sprintf("%.3g", sc[5]),
                " | old ", r((a...) -> e(a...), ref), " | fk ", r((a...) -> body_fk(e, desT, a...), ref),
                " | plain ", r((a...) -> plain(e)(a...), ref), " | exact twin ", r((a...) -> ex(a...), refx))
    end
    # largest intermediate departures over one pass (fk body, T)
    st, pend, xend, zend = desT; seq = _seq(e); h = e.h
    mxi = 0.0; mu = 0.0
    for v in vin
        x, px, y, py, z, pz = v
        for _ in 1:e.nst
            xi, u, y, py, z, pz = O._dk_drift(h, seq[1][2], 0.0, 1.0, 0.0, 1.0, x, px, y, py, z, pz)
            mxi = max(mxi, abs(xi)); mu = max(mu, abs(u))
            for j in 1:length(st)
                u, py = dk_kick_fk(e, seq[2j][2], st[j], xi, u, y, py, z, pz)
                xi, u, y, py, z, pz = O._dk_drift(h, seq[2j + 1][2], st[j]..., xi, u, y, py, z, pz)
                mxi = max(mxi, abs(xi)); mu = max(mu, abs(u))
            end
            x = xend + xi; px = pend + u
        end
    end
    println("  one pass: max |xi| ", @sprintf("%.3g", mxi), " max |u| ", @sprintf("%.3g", mu), "  stations X ",
            join((@sprintf("%.3g", s[3]) for s in st), " "), " P ", join((@sprintf("%.3g", s[1]) for s in st), " "))
end
