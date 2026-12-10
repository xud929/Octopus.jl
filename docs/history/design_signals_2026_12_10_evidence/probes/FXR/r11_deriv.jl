# R1-1: parameter derivatives through the drift-kick route (dual, central difference, complex step)
using Octopus, ForwardDiff
const O = Octopus
u0 = (1e-3, 2e-4, 5e-4, 1e-4, 1e-2, 3e-3)
bendtype(el) = typeof(el).parameters[end]
cases = [
 ("dk bend angle=p (inside, K0 = h)", p -> SBendSpec(L=1.0, angle=p, nst=4, bend_model=:drift_kick), 0.1),
 ("dk bend k1=p o4", p -> SBendSpec(L=1.0, angle=0.1, k1=p, nst=3, integrator_order=4, bend_model=:drift_kick), 0.3),
 ("dk bend h=p, b0 0.1 (K0 off h)", p -> SBendSpec(L=1.0, h=p, b0=0.1, nst=4, bend_model=:drift_kick), 0.12),
 ("multipole h 0.1 K0=p, 0.05 inside edge", p -> MultipoleSpec(L=1.0, h=0.1, kn=(p,), nst=4), 0.05),
 ("multipole h 0.1 K0=p, 0.0499 outside", p -> MultipoleSpec(L=1.0, h=0.1, kn=(p,), nst=4), 0.0499),
 ("multipole h 1 K0=p, 1.5 tie edge", p -> MultipoleSpec(L=0.1, h=1.0, kn=(p,), nst=4), 1.5),
 ("multipole h 1 K0=p, 1.5001 outside", p -> MultipoleSpec(L=0.1, h=1.0, kn=(p,), nst=4), 1.5001),
 ("curved quad h 0.05 k1=p (no K0)", p -> QuadrupoleSpec(L=0.5, k1=p, h=0.05, nst=2), 0.1),
 ("curved quad with K0 h 0.05, k1=p", p -> QuadrupoleSpec(L=0.5, k1=p, h=0.05, kn=(0.05,), nst=2), 0.1),
 ("curved multipole k2=p, K0 0.1 h 0.1", p -> MultipoleSpec(L=1.0, h=0.1, kn=(0.1, 0.2, p), nst=4, integrator_order=4), 2.0),
 ("exact bend h=b0=p", p -> SBendSpec(L=1.0, h=p, b0=p, nst=4), 0.1),
]
for (lbl, f, p0) in cases, k in (1, 2, 5)
    g(p) = compile_runtime(f(p))(u0...)[k]
    try
        r64 = bendtype(compile_runtime(f(p0)))
        rd = bendtype(compile_runtime(f(ForwardDiff.Dual(p0, 1.0))))
        rdm = bendtype(compile_runtime(f(ForwardDiff.Dual(p0, -1.0))))
        rc = bendtype(compile_runtime(f(complex(p0, 1e-20))))
        vd = ForwardDiff.value(g(ForwardDiff.Dual(p0, 1.0)))
        d = ForwardDiff.derivative(g, p0)
        δ = 1e-6 * max(abs(p0), 1e-3)
        fd = (g(p0 + δ) - g(p0 - δ)) / (2δ)
        cs = imag(compile_runtime(f(complex(p0, 1e-20)))(complex.(u0)...)[k]) / 1e-20
        println(rpad(lbl, 42), " k=", k, " route F64/dual+/dual-/cplx ", r64, "/", rd, "/", rdm, "/", rc,
                "  value==F64 ", vd == g(p0), "  d ", d, "  rel(FD) ", abs(d - fd) / abs(d), "  rel(CS) ", abs(d - cs) / abs(d))
    catch e
        println(rpad(lbl, 42), " k=", k, " ERROR ", sprint(showerror, e)[1:min(end, 160)])
    end
end
