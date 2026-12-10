using Octopus
const O = Octopus
setprecision(BigFloat, 256)
include(joinpath(@__DIR__, "override.jl"))
names = (:x, :px, :y, :py, :z, :pz)
function run(spec, T; n = 400, turns = 1)
    specT = O._cross_backend_in_precision(spec, T)
    op = compile_runtime(specT)
    opB = compile_runtime(O._cross_backend_in_precision(specT, BigFloat))
    b = O._contract_default_initial_rep(n, Float64)
    vin = [Tuple(T(getfield(b, k)[i]) for k in names) for i in 1:n]
    trk(f, v) = (for _ in 1:turns; v = f(v...); end; v)
    ref = [trk(opB, big.(v)) for v in vin]
    out = [trk(op, v) for v in vin]
    sc = [maximum(i -> abs(Float64(ref[i][k])), 1:n) for k in 1:6]
    far = [maximum(i -> Float64(abs(big(out[i][k]) - ref[i][k])), 1:n) / Float64(eps(T(sc[k]))) for k in 1:6]
    env = zeros(6)
    for sgn in (1, -1), j in 1:6
        pert = [ntuple(k -> k == j ? (sgn > 0 ? nextfloat(v[k]) : prevfloat(v[k])) : v[k], 6) for v in vin]
        rp = [trk(opB, big.(v)) for v in pert]
        for k in 1:6
            env[k] = max(env[k], maximum(i -> Float64(abs(rp[i][k] - ref[i][k])), 1:n) / Float64(eps(T(sc[k]))))
        end
    end
    return far, env
end
for (lbl, spec) in [("dk k1 1.0 o4 nst3", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
                    ("dk k1 0.3 o4 nst3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, bend_model=:drift_kick)),
                    ("dk o4 nst1 angle 0.3", SBendSpec(L=1.0, angle=0.3, nst=1, integrator_order=4, bend_model=:drift_kick))], T in (Float64, Float32)
    far, env = run(spec, T; turns = 3)
    C = 64 * max(maximum(env), 1)
    println(rpad(lbl, 24), rpad(T, 8), " 3 turns: far max ", round(maximum(far); sigdigits=3), " (", names[argmax(far)], ")  envX ", round(maximum(env); sigdigits=3), "  C_A ", round(C; sigdigits=3), "  ", maximum(far) > C ? "B" : "A")
end
