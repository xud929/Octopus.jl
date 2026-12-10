using Octopus
const O = Octopus
setprecision(BigFloat, 256)
names = (:x, :px, :y, :py, :z, :pz)
for (lbl, spec) in (("quad b0 0.01 o4", QuadrupoleSpec(L=0.4, k1=1.7, b0=0.01, nst=4, integrator_order=4)),
                    ("sext b0 -0.02 o4", SextupoleSpec(L=0.3, k2=5.0, b0=-0.02, nst=3, integrator_order=4))), T in (Float64, Float32)
    specT = O._cross_backend_in_precision(spec, T)
    op = compile_runtime(specT)
    opB = O._lattice_magnet(O._cross_backend_in_precision(specT, BigFloat), Symplectic6DMap(), BigFloat)
    b = O._contract_default_initial_rep(400, Float64)
    vin = [Tuple(T(getfield(b, k)[i]) for k in names) for i in 1:400]
    ref = [opB(big.(v)...) for v in vin]; out = [op(v...) for v in vin]
    d = [let s = maximum(i -> abs(Float64(ref[i][k])), 1:400); s == 0 ? 0.0 : Float64(maximum(i -> abs(big(out[i][k]) - ref[i][k]), 1:400) / eps(T(s))) end for k in 1:6]
    println(rpad(lbl, 20), rpad(T, 8), " z ", round(d[5]; sigdigits=3), "  worst ", names[argmax(d)], " ", round(maximum(d); sigdigits=3))
end
