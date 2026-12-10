using Octopus, ForwardDiff, LinearAlgebra
const O = Octopus
S = zeros(6, 6); for i in 1:3; S[2i-1, 2i] = 1; S[2i, 2i-1] = -1; end
u0 = [1e-3, -2e-4, 5e-4, 1e-4, 1e-3, 3e-3]
for (lbl, sp) in (("dk o4 skew a0.3 k1s 1", SBendSpec(L=1.0, angle=0.3, k1s=1.0, nst=3, integrator_order=4, bend_model=:drift_kick)),
                  ("dk o4 sext a1.2 nst6 k2 30 faces", SBendSpec(L=1.0, angle=1.2, k2=30.0, nst=6, integrator_order=4, bend_model=:drift_kick, e1=0.05, e2=0.03)),
                  ("dk o2 h!=K0 curved multipole K0 0.149", MultipoleSpec(L=1.0, h=0.1, kn=(0.149, 0.4), nst=3)),
                  ("exact weak 1e-9 L 2 nst 4", SBendSpec(L=2.0, angle=1e-9, nst=4, integrator_order=4)),
                  ("exact frame-arc h 0.3 b0 0.14 o4", SBendSpec(L=2.0, h=0.3, b0=0.14, nst=3, integrator_order=4)),
                  ("quad b0 0.01 o4", QuadrupoleSpec(L=0.4, k1=1.7, b0=0.01, nst=4, integrator_order=4)),
                  ("exact b0 = 2h band h 0.2 b0 0.4", SBendSpec(L=1.0, h=0.2, b0=0.4, nst=2)))
    op = compile_runtime(sp)
    f(v) = collect(op(v...))
    J = ForwardDiff.jacobian(f, u0)
    println(rpad(lbl, 40), " route ", rpad(typeof(op).parameters[end], 11), " |J'SJ - S|max ", maximum(abs.(J' * S * J - S)))
end
