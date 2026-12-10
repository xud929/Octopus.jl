include(joinpath(@__DIR__, "far.jl"))
dk(; L=1.0, angle=0.1, nst=3, order=4, kw...) = SBendSpec(; L=L, angle=angle, nst=nst, integrator_order=order, bend_model=:drift_kick, bend_fringe=false, kw...)
for (lbl, sp) in (("pure o4 ESR-like L5.6 a0.0131 nst8", dk(L=5.6, angle=0.0131, nst=8)), ("pure o4 a0.1 nst1", dk(angle=0.1, nst=1)),
                  ("pure o4 a0.3 nst1", dk(angle=0.3, nst=1)), ("pure o4 a0.3 nst3", dk(angle=0.3, nst=3)), ("pure o4 a1.2 nst6", dk(angle=1.2, nst=6)),
                  ("o4 a0.1 nst3 k1 0.03", dk(k1=0.03)), ("o4 a0.1 nst3 k1 0.1", dk(k1=0.1)))
    show(lbl, sp; turns=3, n=1000)
end
