# UF probe: the faces' and the dipole fringe's dipole under the two bend models, and a dual b0 of value 0,
# on the tree the active project names (the base 94781b4 or UF's branch). Float64, one particle per row.
# run: jl-UF --project=<tree> --threads=4 uf_twins.jl
using Octopus, ForwardDiff
const O = Octopus
println("pathof(Octopus) = ", pathof(Octopus))
u = (1.0e-3, 0.0, 1.0e-3, 0.0, 0.0, 0.0)
w = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
dmax(a, b) = maximum(abs.(collect(a) .- collect(b)))
fb(op) = typeof(op).parameters[5]
println("== (a) the twins: L 1, h 0.1, b0 0.08, kn[1] 0.02, nst 64, order 4; max |exact - drift_kick| over the six coordinates, and px")
for (label, kw) in (("no faces, bend_fringe off", (bend_fringe=false,)),
                    ("faces 0.05, bend_fringe off (R1-3 a)", (bend_fringe=false, e1=0.05, e2=0.05)),
                    ("no faces, bend_fringe on", (;)),
                    ("faces 0.05 + bend fringe + fint/hgap", (e1=0.05, e2=-0.03, fint1=0.5, fint2=0.4, hgap1=0.02, hgap2=0.025)),
                    ("faces + face curvature", (bend_fringe=false, e1=0.05, e2=0.05, hface1=0.1, hface2=-0.1)),
                    ("sad hard edge", (bend_fringe_model=:sad,)),
                    ("sad + soft edge (fint/hgap) + faces", (bend_fringe_model=:sad, e1=0.05, e2=0.05, fint1=0.5, hgap1=0.02)),
                    ("faces + gradient kn (0.02, 0.3) + fringe all", (e1=0.05, e2=0.05, fringe=:all, kn2=true)),
                    ("gradient, bend_fringe off, fringe multipole (no faces)", (bend_fringe=false, fringe=:multipole, kn2=true)))
    kwd = Dict{Symbol,Any}(pairs(kw))
    kn = pop!(kwd, :kn2, false) ? (0.02, 0.3) : (0.02,)
    ex = compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.08, kn=kn, nst=64, integrator_order=4, kwd...))
    dk = compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.08, kn=kn, nst=64, integrator_order=4, bend_model=:drift_kick, kwd...))
    all_b0 = compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.1, kn=(0.0, kn[2:end]...), nst=64, integrator_order=4, kwd...))
    for (pn, p) in (("u", u), ("w", w))
        a, b, c = ex(p...), dk(p...), all_b0(p...)
        println("   ", rpad(label, 58), " ", pn, ": max ", dmax(a, b), "  px ", a[2] - b[2], " | exact vs all-in-b0 ", dmax(a, c), "  F ", fb(ex), "/", fb(dk))
    end
end
println("== (b) a dual b0 of value 0 against the Float64 element, and the Float64 element at b0 = +-1e-7 (continuity)")
δ = 1.0e-7
for (label, f) in (("multipole h 0.1, kn (0.1, 0.2), nst 4, faces 0.05 (R1-3 b)", p -> MultipoleSpec(L=1.0, h=0.1, b0=p, kn=(0.1, 0.2), nst=4, e1=0.05, e2=0.05)),
                   ("multipole h 0.1, kn (0.1, 0.2), nst 4, no faces", p -> MultipoleSpec(L=1.0, h=0.1, b0=p, kn=(0.1, 0.2), nst=4)),
                   ("sbend h 0.1, kn (0.1,), nst 4, faces 0.05", p -> SBendSpec(L=1.0, h=0.1, b0=p, kn=(0.1,), nst=4, e1=0.05, e2=0.05)),
                   ("sbend h 0.1, kn (0.1,), nst 4, bend fringe on", p -> SBendSpec(L=1.0, h=0.1, b0=p, kn=(0.1,), nst=4)))
    v = compile_runtime(f(0.0))(w...)
    dual = compile_runtime(f(ForwardDiff.Dual(0.0, 1.0)))(w...)
    val = ForwardDiff.value.(dual); der = [q isa ForwardDiff.Dual ? ForwardDiff.partials(q)[1] : 0.0 for q in dual]
    hi = compile_runtime(f(δ))(w...); lo = compile_runtime(f(-δ))(w...)
    println("   ", label)
    println("      max |value(dual) - f(0)| ", dmax(val, v), "  x ", val[1] - v[1])
    println("      max |f(+d) - f(0) - d f'| ", maximum(abs.(collect(hi) .- collect(v) .- δ .* der)),
            "  max |f(-d) - f(0) + d f'| ", maximum(abs.(collect(lo) .- collect(v) .+ δ .* der)),
            "  max |f' - fd| ", maximum(abs.(der .- (collect(hi) .- collect(lo)) ./ 2δ)))
end
println("== (c) total dipole zero: b0 0.1, kn[1] -0.1, h 0.1, faces 0.05: the face pair left out (F bits) and the twins")
for kw in ((bend_fringe=false,), (;))
    ex = compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.1, kn=(-0.1,), nst=8, e1=0.05, e2=0.05, kw...))
    dk = compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.1, kn=(-0.1,), nst=8, e1=0.05, e2=0.05, bend_model=:drift_kick, kw...))
    drift = compile_runtime(DriftSpec(L=1.0, h=0.1))
    println("   ", kw, ": F exact ", fb(ex), " dk ", fb(dk), "  max |exact - dk| ", dmax(ex(w...), dk(w...)),
            "  max |exact - curved drift| ", dmax(ex(w...), drift(w...)), "  max |dk - curved drift| ", dmax(dk(w...), drift(w...)))
end
println("== (d) _bend_strength")
println("   (0.08, (0.02,)) ", O._bend_strength(0.08, (0.02,)), "  (0.08, ()) ", O._bend_strength(0.08, ()), "  (0.0, (0.02, 0.3)) ",
        O._bend_strength(0.0, (0.02, 0.3)), "  complex ", O._bend_strength(0.08 + 1e-20im, (0.02 + 0im,)))
