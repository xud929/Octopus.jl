# O4 phase 2: the complex step against the dual through the drift-kick design, the case SD's testset failed at
# with the complex step's design formed in Complex{Float64} (3.08e-16 against 1e-13 of the largest derivative)
using Octopus, ForwardDiff
u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
for (lbl, f, p0) in (("dk order 4, the angle", p -> SBendSpec(L=1.0, angle=p, nst=3, integrator_order=4, bend_model=:drift_kick), 0.1),
                     ("dk order 4, k1", p -> SBendSpec(L=1.0, angle=0.1, k1=p, nst=3, integrator_order=4, bend_model=:drift_kick), 0.3),
                     ("dk order 2, h", p -> SBendSpec(L=1.0, h=p, b0=0.1, nst=4, bend_model=:drift_kick), 0.12),
                     ("exact order 4, the angle", p -> SBendSpec(L=1.0, angle=p, k1=0.3, nst=3, integrator_order=4), 0.1))
    d = compile_runtime(f(ForwardDiff.Dual(p0, 1.0)))(u0...)
    z = compile_runtime(f(complex(p0, 1.0e-20)))(complex.(u0)...)
    dp = [ForwardDiff.partials(d[k])[1] for k in 1:5]
    cs = [imag(z[k]) / 1.0e-20 for k in 1:5]
    println(rpad(lbl, 28), " max |dual - complex step| / max |d| = ", maximum(abs.(dp .- cs)) / maximum(abs.(dp)))
end
