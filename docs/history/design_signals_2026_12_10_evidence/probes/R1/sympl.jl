using Octopus, LinearAlgebra
const O = Octopus
S6 = zeros(6, 6); for i in 1:3; S6[2i-1, 2i] = 1; S6[2i, 2i-1] = -1; end
function jac_cs(f, u)
    J = zeros(6, 6)
    for j in 1:6
        v = ComplexF64.(u); v[j] += 1e-30im
        J[:, j] = imag.(collect(f(v...))) ./ 1e-30
    end
    J
end
u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
u1 = (2.0e-2, -3.0e-2, -1.0e-2, 2.0e-2, 0.0, -0.05)
for (lbl, spec) in [("dk triage faces", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
                    ("dk o4 k1 k2 skew", SBendSpec(L=1.0, angle=0.1, k1=0.3, k2=2.0, ks=(0.0, 0.05), nst=3, integrator_order=4, bend_model=:drift_kick)),
                    ("dk angle 1.0 nst1", SBendSpec(L=1.0, angle=1.0, nst=1, bend_model=:drift_kick)),
                    ("multipole K0 at edge", MultipoleSpec(L=1.0, h=0.1, kn=(0.05, 0.3), nst=4)),
                    ("exact 1e-7 o4 k1", SBendSpec(L=1.0, angle=1.0e-7, kn=[0.0, 0.3, 2.0], nst=2, integrator_order=4)),
                    ("exact h0.3 b0 0.14 (frame arc)", SBendSpec(L=2.0, h=0.3, b0=0.14, nst=2)),
                    ("exact h0.3 b0 0.16 o4", SBendSpec(L=2.0, h=0.3, b0=0.16, nst=2, integrator_order=4)),
                    ("exact straight b0 0.1 o4", SBendSpec(L=2.0, h=0.0, b0=0.1, nst=2, integrator_order=4)),
                    ("quad b0 0.01 o4", QuadrupoleSpec(L=0.4, k1=1.7, b0=0.01, nst=4, integrator_order=4))]
    op = compile_runtime(spec)
    opc = compile_runtime(O._cross_backend_in_precision(spec, Float64))
    for u in (u0, u1)
        J = jac_cs(opc, collect(u))
        r = maximum(abs, J' * S6 * J - S6)
        println(rpad(lbl, 34), " route ", typeof(op).parameters[end], "  |J'SJ - S| = ", r)
    end
end
for (h, b0, L) in ((0.3, 0.3, -0.4), (0.3, 0.14, -0.4), (2e-5, 0.9e-5, 0.5), (1e-9, 1e-9, -0.4), (0.0, 1e-9, 0.5), (0.3, -0.16, 2.0))
    f(x...) = O._lattice_bend(h, b0, L, x...)
    J = jac_cs(f, collect(u0))
    println("kernel h=$h b0=$b0 L=$L |J'SJ - S| = ", maximum(abs, J' * S6 * J - S6))
end
