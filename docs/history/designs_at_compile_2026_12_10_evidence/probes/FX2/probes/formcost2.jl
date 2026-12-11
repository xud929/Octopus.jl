# FX2 probe: the review's R2-6 routes (its probe formcost.jl: one drift-kick bend, the curved potential re-formed in
# 256 bits), compile cost in us, Float64 / dual (one partial) / complex step: "same" the minimum over 200 compiles of
# one spec (a memo hit on a memoizing tree), "fresh" the minimum over 50 compiles at angles never compiled before.
using Octopus, ForwardDiff, Printf
const O = Octopus
cases = (("dk pure dipole o4 nst3", p -> SBendSpec(L=1.0, angle=p, nst=3, integrator_order=4, bend_model=:drift_kick)),
         ("dk k1 o4 nst3 (potential M 8)", p -> SBendSpec(L=1.0, angle=p, k1=0.5, nst=3, integrator_order=4, bend_model=:drift_kick)),
         ("dk k1 k2 o4 curved_order 12", p -> SBendSpec(L=1.0, angle=p, k1=0.5, k2=3.0, nst=3, integrator_order=4, bend_model=:drift_kick, curved_order=12)),
         ("dk k1 o2 nst3", p -> SBendSpec(L=1.0, angle=p, k1=0.5, nst=3, bend_model=:drift_kick)),
         ("exact k1 o4 nst3", p -> SBendSpec(L=1.0, angle=p, k1=0.5, nst=3, integrator_order=4)),
         ("quadrupole (no design)", p -> QuadrupoleSpec(L=0.5, k1=p, nst=4, integrator_order=4)))
const C = Ref(0)
for (label, f) in cases
    for (tl, mk) in (("Float64", a -> a), ("Dual", a -> ForwardDiff.Dual(a, 1.0)), ("Complex", a -> complex(a, 1e-20)))
        s = f(mk(0.1))
        compile_runtime(s)
        same = minimum(@elapsed(compile_runtime(s)) for _ in 1:200)
        fresh = minimum(1:50) do _
            C[] += 1
            sp = f(mk(0.1 * (1 + C[] * 1.0e-12)))
            @elapsed compile_runtime(sp)
        end
        @printf("%-34s %-8s same %9.1f us   fresh %9.1f us\n", label, tl, same * 1e6, fresh * 1e6)
    end
end
