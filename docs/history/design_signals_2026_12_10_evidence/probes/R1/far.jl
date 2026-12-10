using Octopus
const O = Octopus
setprecision(BigFloat, 256)
include(joinpath(@__DIR__, "override.jl"))
names = (:x, :px, :y, :py, :z, :pz)
function far(spec, T; n = 400, scale_beam = 1.0)
    specT = O._cross_backend_in_precision(spec, T)
    op = compile_runtime(specT)
    opB = compile_runtime(O._cross_backend_in_precision(specT, BigFloat))
    b = O._contract_default_initial_rep(n, Float64)
    vin = [Tuple(T(scale_beam * getfield(b, k)[i]) for k in names) for i in 1:n]
    ref = [opB(big.(v)...) for v in vin]
    out = [op(v...) for v in vin]
    d = map(1:6) do k
        s = maximum(i -> abs(Float64(ref[i][k])), 1:n)
        e = maximum(i -> abs(big(out[i][k]) - ref[i][k]), 1:n)
        s == 0 ? Float64(e) : Float64(e / eps(T(s)))
    end
    return d, typeof(op).parameters[end]
end
cases = [
 ("dk k1 0.3 o4 nst3 co8", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, bend_model=:drift_kick)),
 ("dk k1 0.3 o4 nst3 co2", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, curved_order=2, bend_model=:drift_kick)),
 ("dk k1 0.3 o2 nst3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, bend_model=:drift_kick)),
 ("dk k1 0.3 o4 nst12", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=12, integrator_order=4, bend_model=:drift_kick)),
 ("dk k1 1.0 o4 nst3", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
 ("dk o4 nst3 (no k1)", SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick)),
 ("dk o4 nst1 angle 0.3", SBendSpec(L=1.0, angle=0.3, nst=1, integrator_order=4, bend_model=:drift_kick)),
 ("dk o4 nst1 angle 0.1", SBendSpec(L=1.0, angle=0.1, nst=1, integrator_order=4, bend_model=:drift_kick)),
 ("dk o2 nst1 angle 0.3", SBendSpec(L=1.0, angle=0.3, nst=1, bend_model=:drift_kick)),
 ("exact k1 0.3 o4 nst3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4)),
 ("plain body: dk o4 nst1 angle 0.3 h0.3 K0 0.149", SBendSpec(L=1.0, h=0.3, b0=0.149, nst=1, integrator_order=4, bend_model=:drift_kick)),
 ("ESR-like dk o4 nst8 angle 0.0128 L 3.6", SBendSpec(L=3.6, angle=0.0128, nst=8, integrator_order=4, bend_model=:drift_kick)),
]
for (lbl, spec) in cases, T in (Float64, Float32)
    d, r = far(spec, T)
    k = argmax(d)
    println(rpad(lbl, 46), rpad(T, 8), rpad(r, 11), " worst ", names[k], " ", round(d[k]; sigdigits=3), "  [", join(round.(d; sigdigits=3), " "), "]")
end
