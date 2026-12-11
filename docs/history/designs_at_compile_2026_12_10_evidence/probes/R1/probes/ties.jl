# R1 probe: derivatives at the binary-exact regime ties, both partial signs: |b0| = |h|/2 (`_bend_departs`, primal)
# and |2h - b0| = |h|/16 (`_bend_design_excess`'s band, read on the dual at compile), and the dk window edge K0 = h/2.
using Octopus, ForwardDiff
pd(x) = x isa ForwardDiff.Dual ? ForwardDiff.partials(x)[1] : 0.0
u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
cases = (("b0 = h/2 tie, d/db0", p -> SBendSpec(L=0.5, h=0.5, b0=p, bend_fringe=false), 0.25),
         ("2h - b0 = h/16 tie, d/db0", p -> SBendSpec(L=0.5, h=0.5, b0=p, bend_fringe=false), 0.96875),
         ("2h - b0 = h/16 tie, o4 k1, d/db0", p -> SBendSpec(L=1.0, h=0.5, b0=p, k1=0.2, nst=4, integrator_order=4, bend_fringe=false), 0.96875),
         ("dk window edge K0 = h/2, d/dK0", p -> MultipoleSpec(L=0.5, h=0.5, kn=(p, 0.3), nst=4, integrator_order=4), 0.25))
for (lab, f, p0) in cases
    g(p) = compile_runtime(f(p))(u0...)
    v = g(p0); pl = g(ForwardDiff.Dual(p0, 1.0)); mi = g(ForwardDiff.Dual(p0, -1.0))
    δ = 1e-7; hi = g(p0 + δ); lo = g(p0 - δ)
    worst = 0.0; valbit = true; sym = true
    for k in 1:5
        dp = pd(pl[k]); dm = -pd(mi[k])
        fd = (hi[k] - lo[k]) / 2δ
        worst = max(worst, abs(dp - fd) / max(abs(fd), 1e-12))
        valbit &= ForwardDiff.value(pl[k]) == v[k] && ForwardDiff.value(mi[k]) == v[k]
        sym &= abs(dp - dm) <= 1e-12 * max(abs(dp), 1e-12)
    end
    println(rpad(lab, 40), " values bitwise Float64 ", valbit, ", +1 / -1 derivatives agree ", sym, ", worst rel diff from central FD ", worst)
end
