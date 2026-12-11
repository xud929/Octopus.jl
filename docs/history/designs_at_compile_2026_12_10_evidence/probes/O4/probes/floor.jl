# O4 phase 1: the floor of any kernel that holds the state in T between body steps. "floor": the 256-bit
# body (the full-kick body in BigFloat, its design formed in BigFloat; the base kernel's map to 1e-27) with
# the six coordinates rounded to T after every body step (and at the faces); "floor-sub": rounded after every
# sub-map as departures (xi, u, y, py, z, pz), the full-kick kernel with exact arithmetic inside each sub-map.
# Against the 256-bit result, ulps of each coordinate's scale, the point's beam, N particles, TURNS turns; old
# and fk beside them. Instances: the worst of the grid and the rows by fk.
include(joinpath(@__DIR__, "fk_lib.jl"))
using Printf
const N = parse(Int, get(ENV, "N", "400"))
const TURNS = parse(Int, get(ENV, "TURNS", "3"))
rT(::Type{T}, v) where {T} = map(a -> big(T(a)), v)
function body_floor(e, des, ::Type{T}, v; sub::Bool) where {T}
    x, px, y, py, z, pz = rT(T, O._entrance(e, v...))
    h = e.h; st, pend, xend, zend = des; seq = _seq(e)
    z0, o1 = zero(h), one(h)
    for _ in 1:e.nst
        xi, u, y, py, z, pz = O._dk_drift(h, seq[1][2], z0, o1, z0, o1, x, px, y, py, z, pz)
        sub && ((xi, u, y, py, z, pz) = rT(T, (xi, u, y, py, z, pz)))
        for j in 1:length(st)
            u, py = dk_kick_fk(e, seq[2j][2], st[j], xi, u, y, py, z, pz)
            sub && ((u, py) = rT(T, (u, py)))
            xi, u, y, py, z, pz = O._dk_drift(h, seq[2j + 1][2], st[j]..., xi, u, y, py, z, pz)
            sub && ((xi, u, y, py, z, pz) = rT(T, (xi, u, y, py, z, pz)))
        end
        x, px, y, py, z, pz = rT(T, (xend + xi, pend + u, y, py, z, pz))
    end
    return rT(T, O._exit(e, x, px, y, py, z, pz))
end
mk(; angle = 0.1, k1 = 0.0, k2 = 0.0, nst = 3, order = 4, L = 1.0) =
    SBendSpec(L = L, angle = angle, k1 = k1, k2 = k2, nst = nst, integrator_order = order, bend_model = :drift_kick, bend_fringe = false)
cases = [("a 0.1 nst 3 k1 1", mk(k1 = 1.0)), ("a 0.3 nst 3 k1 1", mk(angle = 0.3, k1 = 1.0)),
         ("a 1.2 nst 6 k1 3", mk(angle = 1.2, k1 = 3.0, nst = 6)), ("a 1.2 nst 3 k1 -0.3", mk(angle = 1.2, k1 = -0.3, nst = 3)),
         ("o2 a 1.2 nst 6 k1 3", mk(angle = 1.2, k1 = 3.0, nst = 6, order = 2)),
         ("pure dipole 0.6 rad/step", mk(angle = 1.2, nst = 2)), ("a 0.3 nst 2 k1 1", mk(angle = 0.3, k1 = 1.0, nst = 2))]
for T in (Float64, Float32), (lbl, spec) in cases
    e, eB = instance(spec, T)
    desB = design_full(eB); desT = design_in(desB, T)
    vin = beam(N, T)
    ref = Vector{Any}(undef, N); fl = Vector{Any}(undef, N); fs = Vector{Any}(undef, N)
    Threads.@threads for i in 1:N
        ref[i] = trk(eB, big.(vin[i]), TURNS)
        fl[i] = trk((a...) -> body_floor(eB, desB, T, a; sub = false), big.(vin[i]), TURNS)
        fs[i] = trk((a...) -> body_floor(eB, desB, T, a; sub = true), big.(vin[i]), TURNS)
    end
    old = [trk(e, v, TURNS) for v in vin]
    fk = [trk((a...) -> body_fk(e, desT, a...), v, TURNS) for v in vin]
    r(o) = (d = dist(o, ref, T); @sprintf("%s %.4g", NAMES[argmax(d)], maximum(d)))
    println(rpad(lbl, 28), rpad(T, 8), " TURNS $TURNS | old ", r(old), " | fk ", r(fk), " | floor-sub ", r(fs), " | floor ", r(fl))
end
