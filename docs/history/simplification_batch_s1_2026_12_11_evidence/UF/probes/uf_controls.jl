# UF probe: the twins' own integration difference with a gradient (the control for the "every fringe" row), and
# the total-zero magnet against the same :exact magnet without faces, on the tree the active project names.
# run: jl-UF --project=<tree> --threads=4 uf_controls.jl
using Octopus
println("pathof(Octopus) = ", pathof(Octopus))
u = (1.0e-3, 0.0, 1.0e-3, 0.0, 0.0, 0.0)
w = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
dmax(a, b) = maximum(abs.(collect(a) .- collect(b)))
tw(kw) = map(m -> compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.08, nst=64, integrator_order=4, bend_model=m, kw...)), (:exact, :drift_kick))
for (label, kw) in (("gradient, no faces, no edge, no fringe", (kn=(0.02, 0.3), bend_fringe=false)),
                    ("gradient, no faces, edge on, no multipole fringe", (kn=(0.02, 0.3),)),
                    ("gradient, faces, edge, every fringe", (kn=(0.02, 0.3), e1=0.05, e2=0.05, fringe=:all)))
    ex, dk = tw(kw)
    println("   ", rpad(label, 50), " u: ", dmax(ex(u...), dk(u...)), "  w: ", dmax(ex(w...), dk(w...)))
end
println("== total zero (b0 0.1, kn[1] -0.1, h 0.1), nst 8: faced :exact against the faceless :exact, bitwise?")
for kw in ((bend_fringe=false,), (;))
    faced = compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.1, kn=(-0.1,), nst=8, e1=0.05, e2=0.05, kw...))
    bare = compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.1, kn=(-0.1,), nst=8, bend_fringe=false))
    println("   ", kw, ": === ", faced(w...) === bare(w...), "  max ", dmax(faced(w...), bare(w...)))
end
