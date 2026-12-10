using Octopus
const O = Octopus
println("ForwardDiff loaded: ", isdefined(Main, :ForwardDiff) || (try; @eval using ForwardDiff; true; catch e; println(e); false; end))
using ForwardDiff
u0 = (1e-3, 2e-4, 5e-4, 1e-4, 1e-2, 3e-3)
for (lbl, f) in (("sbend :exact, h=b0=p", p -> SBendSpec(L=1.0, h=p, b0=p, nst=4)),
                 ("sbend :drift_kick, h=b0=p", p -> SBendSpec(L=1.0, h=p, b0=p, nst=4, bend_model=:drift_kick)),
                 ("sbend :drift_kick, k1=p", p -> SBendSpec(L=1.0, angle=0.1, k1=p, nst=4, bend_model=:drift_kick)),
                 ("curved quad h=0.05, k1=p (no K0)", p -> QuadrupoleSpec(L=0.5, k1=p, h=0.05, nst=2)),
                 ("multipole h 0.1, K0=p", p -> MultipoleSpec(L=1.0, h=0.1, kn=(p,), nst=4)))
    try
        d = ForwardDiff.derivative(p -> compile_runtime(f(p))(u0...)[2], 0.1)
        println(lbl, ": d px/dp = ", d)
    catch e
        println(lbl, ": ERROR ", sprint(showerror, e)[1:min(end, 200)])
    end
end
