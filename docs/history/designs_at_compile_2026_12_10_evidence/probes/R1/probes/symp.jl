# R1 probe: symplecticity |J' S J - S| of the compiled bend (stored design) against the on-the-fly form, by a
# complex step on the coordinates, several regimes (sector, weak, straight frame, b0 = 2h, direct branch,
# order 4 with backward substeps, a drift-kick body).
using Octopus, LinearAlgebra
const O = Octopus
S6 = kron(Matrix{Float64}(I, 3, 3), [0.0 1.0; -1.0 0.0])
u0 = (1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 2.0e-3, 1.0e-3)
jac(f) = (J = zeros(6, 6); for j in 1:6; v = ComplexF64.(collect(u0)); v[j] += 1e-30im; J[:, j] = imag.(collect(f(v...))) ./ 1e-30; end; J)
for (lab, h, b0, L, extra) in (("sector", 0.3, 0.3, 0.5, (;)), ("weak", 0.3, 0.1, 0.5, (;)), ("straight", 0.0, 0.3, 0.5, (;)),
                               ("b0=2h", 0.3, 0.6, 2.0, (;)), ("direct 2.5 rad", 1.25, 1.25, 2.0, (;)),
                               ("o4 k1", 0.3, 0.3, 1.0, (k1=0.4, nst=3, integrator_order=4)),
                               ("dk o4", 0.3, 0.3, 1.0, (nst=3, integrator_order=4, bend_model=:drift_kick)))
    op = compile_runtime(SBendSpec(; L=L, h=h, b0=b0, bend_fringe=false, extra...))
    Jc = jac(op)
    e_c = maximum(abs, Jc' * S6 * Jc - S6)
    e_f = isempty(extra) ? maximum(abs, (Jf = jac((v...) -> O._lattice_bend(h, b0, L, v...)); Jf' * S6 * Jf - S6)) : NaN
    println(rpad(lab, 16), " compiled ", e_c, "   on-the-fly ", e_f)
end
