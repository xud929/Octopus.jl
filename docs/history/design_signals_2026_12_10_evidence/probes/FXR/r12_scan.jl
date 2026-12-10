# R1-2: the order-4 drift-kick body's distance from its 256-bit result (one pass, CPU) against the
# gradient, the step and the angle; the departure's largest intermediate |u| against the final px scale.
using Octopus
const O = Octopus
setprecision(BigFloat, 256)
names = (:x, :px, :y, :py, :z, :pz)
plain(op) = (P = typeof(op).parameters; O.LatticeMagnet{P[1],P[2],P[3],P[4],P[5],P[6],P[7],P[8],false}((getfield(op, f) for f in fieldnames(typeof(op)))...))
function far(spec, T; n = 400, turns = 1, useplain = false)
    specT = O._cross_backend_in_precision(spec, T)
    op = compile_runtime(specT); useplain && (op = plain(op))
    opB = compile_runtime(O._cross_backend_in_precision(specT, BigFloat))
    @assert typeof(opB).parameters[2] === BigFloat && precision(BigFloat) == 256
    b = O._contract_default_initial_rep(n, Float64)
    vin = [Tuple(T(getfield(b, k)[i]) for k in names) for i in 1:n]
    trk(f, v) = (for _ in 1:turns; v = f(v...); end; v)
    ref = [trk(opB, big.(v)) for v in vin]
    out = [trk(op, v) for v in vin]
    d = map(1:6) do k
        s = maximum(i -> abs(Float64(ref[i][k])), 1:n)
        e = maximum(i -> abs(big(out[i][k]) - ref[i][k]), 1:n)
        s == 0 ? Float64(e) : Float64(e / eps(T(s)))
    end
    return d, typeof(op).parameters[end]
end
function umax(spec)
    elem = compile_runtime(spec)
    typeof(elem).parameters[end] === :drift_kick || return NaN, NaN
    T = Float64; h = elem.h; hstep = elem.L / elem.nst; K0 = O._dk_dipole(elem)
    st, pend, xend = O._dk_design(elem, K0, hstep)
    b = O._contract_default_initial_rep(400, Float64)
    um = 0.0; pf = 0.0
    if typeof(elem).parameters[4] == 4
        d1 = T(O._FR_D1) * hstep; d2 = T(O._FR_D2) * hstep; k1 = T(O._FR_K1) * hstep; k2 = T(O._FR_K2) * hstep
        for i in 1:400
            x, px, y, py, z, pz = (getfield(b, k)[i] for k in names)
            for _ in 1:elem.nst
                xi, u, y, py, z, pz = O._dk_drift(h, d1, 0.0, 1.0, 0.0, 1.0, x, px, y, py, z, pz)
                _, u, y, py, z, pz = O._dk_step_kick(elem, k1, st[1][3] + xi, u, y, py, z, pz); um = max(um, abs(u))
                xi, u, y, py, z, pz = O._dk_drift(h, d2, st[1]..., xi, u, y, py, z, pz); um = max(um, abs(u))
                _, u, y, py, z, pz = O._dk_step_kick(elem, k2, st[2][3] + xi, u, y, py, z, pz); um = max(um, abs(u))
                xi, u, y, py, z, pz = O._dk_drift(h, d2, st[2]..., xi, u, y, py, z, pz); um = max(um, abs(u))
                _, u, y, py, z, pz = O._dk_step_kick(elem, k1, st[3][3] + xi, u, y, py, z, pz); um = max(um, abs(u))
                xi, u, y, py, z, pz = O._dk_drift(h, d1, st[3]..., xi, u, y, py, z, pz)
                x = xend + xi; px = pend + u
            end
            pf = max(pf, abs(px))
        end
    end
    return um, pf
end
mk(; angle = 0.1, k1 = 0.0, k2 = 0.0, nst = 3, order = 4, L = 1.0) =
    SBendSpec(L = L, angle = angle, k1 = k1, k2 = k2, nst = nst, integrator_order = order, bend_model = :drift_kick, bend_fringe = false)
cases = Any[]
if get(ENV, "R12_SET", "") == "gridworst"
    for (a, n, k) in ((1.2, 6, 3.0), (0.3, 3, 1.0), (1.2, 3, -0.3), (0.3, 2, 1.0), (0.1, 2, 1.0), (1.2, 2, -1.0), (0.6, 3, 3.0))
        push!(cases, ("dk o4 a $a nst $n k1 $k", mk(angle = a, nst = n, k1 = k)))
    end
    push!(cases, ("exact o4 a 1.2 nst 6 k1 3.0", SBendSpec(L = 1.0, angle = 1.2, nst = 6, k1 = 3.0, integrator_order = 4, bend_fringe = false)))
    push!(cases, ("exact o4 a 0.3 nst 3 k1 1.0", SBendSpec(L = 1.0, angle = 0.3, nst = 3, k1 = 1.0, integrator_order = 4, bend_fringe = false)))
elseif get(ENV, "R12_SET", "") == "steep"
    push!(cases, ("dk o4 nst2 angle 1.2", mk(angle = 1.2, nst = 2)))
    push!(cases, ("dk o4 nst1 angle 0.6", mk(angle = 0.6, nst = 1)))
    push!(cases, ("dk o4 nst2 angle 1.0", mk(angle = 1.0, nst = 2)))
    push!(cases, ("dk o4 nst4 angle 1.2", mk(angle = 1.2, nst = 4)))
    push!(cases, ("dk o2 nst2 angle 1.2", mk(angle = 1.2, nst = 2, order = 2)))
    push!(cases, ("exact o4 nst2 angle 1.2", SBendSpec(L = 1.0, angle = 1.2, nst = 2, integrator_order = 4, bend_fringe = false)))
else
for k1 in (0.0, 0.03, 0.1, 0.3, 1.0, 3.0); push!(cases, ("o4 nst3 angle 0.1 k1 $k1", mk(k1 = k1))); end
for nst in (1, 2, 6, 12); push!(cases, ("o4 nst$nst angle 0.1 k1 1.0", mk(k1 = 1.0, nst = nst))); end
for (a, n) in ((0.3, 1), (0.1, 1), (0.03, 1), (0.6, 1), (0.3, 3)); push!(cases, ("o4 nst$n angle $a k1 0", mk(angle = a, nst = n))); end
push!(cases, ("o4 nst3 angle 0.1 k2 5", mk(k2 = 5.0)))
push!(cases, ("o4 nst3 angle 0.1 k1 -1.0", mk(k1 = -1.0)))
push!(cases, ("o2 nst3 angle 0.1 k1 1.0", mk(k1 = 1.0, order = 2)))
push!(cases, ("exact o4 nst3 angle 0.1 k1 1.0", SBendSpec(L = 1.0, angle = 0.1, k1 = 1.0, nst = 3, integrator_order = 4, bend_fringe = false)))
push!(cases, ("curved multipole o4 h 0.1 K0 0.1 k1 1", MultipoleSpec(L = 1.0, h = 0.1, kn = (0.1, 1.0), nst = 3, integrator_order = 4)))
end
turns = parse(Int, get(ENV, "R12_TURNS", "1"))
for (lbl, spec) in cases
    um, pf = umax(spec)
    for T in (Float64, Float32)
        d, r = far(spec, T; turns = turns)
        dp = get(ENV, "R12_PLAIN", "0") == "1" ? maximum(first(far(spec, T; turns = turns, useplain = true))) : NaN
        k = argmax(d)
        println(rpad(lbl, 42), rpad(T, 8), rpad(r, 11), " worst ", names[k], " ", round(d[k]; sigdigits = 3),
                "  [", join(round.(d; sigdigits = 3), " "), "]  plain ", round(dp; sigdigits = 3),
                "  max|u| ", round(um; sigdigits = 2), " pxf ", round(pf; sigdigits = 2), " ratio ", round(um / pf; sigdigits = 2))
    end
end
