# R2 probe: compile cost of one drift-kick bend (unit O4's full-kick design formed in 256 bits, the curved potential
# re-formed in BigFloat) against PREO4 (unit SD's constant-only design in 256 bits) and BASE (per-particle design):
# min over 200 compiles, Float64, and a dual (one partial) and a complex step.
using Octopus, ForwardDiff
const O = Octopus
cases = (("dk pure dipole o4 nst3", p -> SBendSpec(L=1.0, angle=p, nst=3, integrator_order=4, bend_model=:drift_kick)),
         ("dk k1 o4 nst3 (potential M 8)", p -> SBendSpec(L=1.0, angle=p, k1=0.5, nst=3, integrator_order=4, bend_model=:drift_kick)),
         ("dk k1 k2 o4 curved_order 12", p -> SBendSpec(L=1.0, angle=p, k1=0.5, k2=3.0, nst=3, integrator_order=4, bend_model=:drift_kick, curved_order=12)),
         ("dk k1 o2 nst3", p -> SBendSpec(L=1.0, angle=p, k1=0.5, nst=3, bend_model=:drift_kick)),
         ("quadrupole (no design)", p -> QuadrupoleSpec(L=0.5, k1=p, nst=4, integrator_order=4)))
for (label, f) in cases
    for (tl, p) in (("Float64", 0.1), ("Dual", ForwardDiff.Dual(0.1, 1.0)), ("Complex", complex(0.1, 1e-20)))
        s = f(p)
        compile_runtime(s)
        t = minimum(@elapsed(compile_runtime(s)) for _ in 1:200)
        println(rpad(label, 34), " ", rpad(tl, 8), " compile min ", round(t * 1e6; sigdigits=4), " us")
    end
end
