# R1 probe: the kept rule `bend = !(b0 == 0)` on a dual b0 of value 0, where the magnet ALSO carries a
# kick dipole K0 (kn[1]) -- the drift-kick window, the plain body, with and without pole faces -- and the
# large-step warning's `BEND !== true` on the same element.
# run: jl-R1 --project=<tree> dualb0.jl
using Octopus, ForwardDiff, Test, Logging
const O = Octopus
u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
route(op) = typeof(op).parameters[9]
fbits(op) = typeof(op).parameters[5]
cases = (
  ("curved h0.1, K0=h in kick (dk window), no faces", p -> MultipoleSpec(L=1.0, h=0.1, b0=p, kn=(0.1, 0.2), nst=4)),
  ("curved h0.1, K0=h in kick, faces e 0.05", p -> MultipoleSpec(L=1.0, h=0.1, b0=p, kn=(0.1, 0.2), nst=4, e1=0.05, e2=0.05)),
  ("sbend angle 0.1 K0 via k0? (h, kn=(0.1,), faces)", p -> SBendSpec(L=1.0, h=0.1, b0=p, kn=(0.1,), nst=4, e1=0.05, e2=0.05)),
  ("sbend dk-form, bend_fringe on", p -> SBendSpec(L=1.0, h=0.1, b0=p, kn=(0.1,), nst=4)),
)
for (label, f) in cases
    g(p) = compile_runtime(f(p))(u0...)
    v = g(0.0)
    dplus = g(ForwardDiff.Dual(0.0, 1.0))
    δ = 1e-7
    hi, lo = g(δ), g(-δ)
    println("== ", label)
    println("   route primal ", route(compile_runtime(f(0.0))), " F=", fbits(compile_runtime(f(0.0))),
            " | route dual ", route(compile_runtime(f(ForwardDiff.Dual(0.0, 1.0)))), " F=", fbits(compile_runtime(f(ForwardDiff.Dual(0.0, 1.0)))),
            " | route +delta ", route(compile_runtime(f(δ))), " F=", fbits(compile_runtime(f(δ))))
    for k in 1:5
        val = ForwardDiff.value(dplus[k]); d = ForwardDiff.partials(dplus[k])[1]
        println("   k=", k, " value(dual)-f(0) = ", val - v[k], "  f(+δ)-f(0) = ", hi[k] - v[k], "  f(-δ)-f(0) = ", lo[k] - v[k],
                "  dual deriv ", d, "  fd(+-) ", (hi[k] - lo[k]) / 2δ)
    end
end
# The large-step warning on an element the Float64 evaluation warns on, at a dual b0 of value 0.
println("== warning: Float64 b0 = 0 vs dual b0 of value 0 (angle-free curved magnet, K0 = h = 0.8, nst 1, order 4)")
mk(p) = MultipoleSpec(L=1.0, h=0.8, b0=p, kn=(0.8,), nst=1, integrator_order=4)
for p in (0.0, ForwardDiff.Dual(0.0, 1.0), 1e-12)
    logs = Test.collect_test_logs(() -> compile_runtime(mk(p)))[1]
    w = filter(l -> l.level == Logging.Warn && occursin("design term", string(l.message)), logs)
    op = compile_runtime(mk(p))
    v = (1e-4, 0.0, 1e-4, 0.0, 0.0, 0.0)
    for _ in 1:3; v = op(v...); end
    println("   b0 = ", p, ": route ", route(op), ", warnings ", length(w), ", after 3 passes x = ", v[1])
end
