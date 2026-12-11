# O4 phase 2: quick check of the implemented body (src/) against the 256-bit plain body (BEND = false over the
# same fields, no design) and against its own 256-bit evaluation, one pass and three turns, a few instances.
using Octopus
const O = Octopus
setprecision(BigFloat, 256)
names = (:x, :px, :y, :py, :z, :pz)
plain(op) = (P = typeof(op).parameters; O.LatticeMagnet{P[1],P[2],P[3],P[4],P[5],P[6],P[7],P[8],false,Nothing}(
    (getfield(op, f) for f in fieldnames(typeof(op)) if f !== :design)..., nothing))
beam(n, T) = (b = O._contract_default_initial_rep(n, Float64); [Tuple(T(getfield(b, k)[i]) for k in names) for i in 1:n])
trk(f, v, t) = (for _ in 1:t; v = f(v...); end; v)
function dist(out, ref, T)
    n = length(ref)
    maximum(1:6) do k
        s = maximum(i -> abs(Float64(ref[i][k])), 1:n)
        e = maximum(i -> abs(big(out[i][k]) - ref[i][k]), 1:n)
        s == 0 ? Float64(e) : Float64(e / eps(T(s)))
    end
end
sb(; kw...) = SBendSpec(; bend_model = :drift_kick, bend_fringe = false, kw...)
cases = [("o2 a 0.1 nst 4", sb(L = 1.0, angle = 0.1, nst = 4)),
         ("o4 a 0.1 nst 3 k1 1", sb(L = 1.0, angle = 0.1, k1 = 1.0, nst = 3, integrator_order = 4)),
         ("o4 L -1 a 0.1 k1 1", sb(L = -1.0, angle = 0.1, k1 = 1.0, nst = 3, integrator_order = 4)),
         ("o4 a 1.2 nst 6 k1 3", sb(L = 1.0, angle = 1.2, k1 = 3.0, nst = 6, integrator_order = 4)),
         ("o4 pure dipole 0.6 rad/step", sb(L = 1.0, angle = 1.2, nst = 2, integrator_order = 4)),
         ("o4 curved mpole h 0.1 kn (0.1,1,5)", MultipoleSpec(L = 1.0, h = 0.1, kn = (0.1, 1.0, 5.0), nst = 3, integrator_order = 4)),
         ("o4 K0 = 3h/2", sb(L = 1.0, h = 0.2, kn = (0.3, 0.5), nst = 3, integrator_order = 4)),
         ("o4 skew k1s 1", sb(L = 1.0, angle = 0.3, k1s = 1.0, nst = 3, integrator_order = 4)),
         ("o4 faces k1 1", SBendSpec(L = 1.0, angle = 0.1, k1 = 1.0, nst = 3, integrator_order = 4, bend_model = :drift_kick,
                                     e1 = 0.05, e2 = 0.03, fint1 = 0.5, hgap1 = 0.02))]
for (lbl, spec) in cases
    eB = compile_runtime(O._cross_backend_in_precision(spec, BigFloat))
    @assert typeof(eB).parameters[9] === :drift_kick
    vB = beam(64, BigFloat)
    a = [trk(eB, v, 3) for v in vB]; b = [trk(plain(eB), v, 3) for v in vB]
    rel = maximum(k -> Float64(maximum(i -> abs(a[i][k] - b[i][k]), 1:64) / max(maximum(i -> abs(b[i][k]), 1:64), big(1e-300))), 1:6)
    out = String[]
    for T in (Float64, Float32), t in (1, 3)
        e = compile_runtime(O._cross_backend_in_precision(spec, T))
        eT = compile_runtime(O._cross_backend_in_precision(O._cross_backend_in_precision(spec, T), BigFloat))
        vin = beam(400, T)
        ref = Vector{Any}(undef, 400)
        Threads.@threads for i in 1:400; ref[i] = trk(eT, big.(vin[i]), t); end
        push!(out, "$(T == Float64 ? "F64" : "F32") t$t $(round(dist([trk(e, v, t) for v in vin], ref, T); sigdigits = 4))")
    end
    println(rpad(lbl, 36), " new vs plain in 256 bits (3 turns) ", round(rel; sigdigits = 2), " | from exact: ", join(out, ", "))
end
