# U7 (the rounding simplification batch's second session, 2026-12-11): the order-2 grids' instances (grid, order,
# label, drift-kick spec, spec twin), shared by grids.jl and agree.jl. Every instance at integrator order 2.
#   G1o2, G2o2, G3o2: the note's tuned grids (unit U6's grid_instances.jl) at order 2
#   FX1a, FX1b: fix unit FX1's two grids at order 2, exactly as U6 built them (7722 instances)
#   IG2a, IG2b: U7's independent grids, built before any order-2 score was read:
#     IG2a: MultipoleSpec, L 0.5 and 2.0, h = angle / L, K0 = h (1 + d), d = +-1e-3, +-1e-2, +-3e-2, +-1e-1, k1 -3 to 3,
#           nst 1, 2, 3, 5, 7, 10, 12, 16, angle 0.1 to 1.5 per pass; twin b0 = K0, kn = (0, k1)
#     IG2b: SBendSpec bend_model = :drift_kick (K0 = h exactly, the translated lattices' case) with its default
#           hard-edge fringe, faces e1 = e2 = 0 or angle / 2, L 0.5, 1, 2, k1 -3 to 3, nst 1 to 16, angle 0.1 to 1.5
#           per pass; twin the same spec with bend_model = :exact
instances = Tuple{String,Int,String,Any,Any}[]
for a in (0.1, 0.2, 0.3, 0.45, 0.6, 0.8, 1.0, 1.2), k1 in (-3.0, -1.0, -0.3, 0.0, 0.3, 1.0, 3.0), nst in (1, 2, 3, 4, 6)
    mk(model) = SBendSpec(L=1.0, angle=a, k1=k1, nst=nst, integrator_order=2, bend_model=model, bend_fringe=false)
    push!(instances, ("G1o2", 2, "angle=$a k1=$k1 nst=$nst", mk(:drift_kick), mk(:exact)))
end
for h in (0.6, 0.8, 1.0, 1.2), nst in (1, 2), k1 in (0.0, 0.5, -0.5), (lab, b0f, K0f) in (
        ("f0", 0.0, 1.0), ("f0.25", 0.25, 0.75), ("f0.4", 0.4, 0.6), ("f0.5", 0.5, 0.5), ("f0.55", 0.55, 0.45),
        ("f0.6", 0.6, 0.4), ("f0.75", 0.75, 0.25), ("K0=0.45h", 0.0, 0.45), ("K0=0.3h", 0.0, 0.3))
    spec = MultipoleSpec(L=1.0, h=h, b0=b0f * h, kn=k1 == 0 ? (K0f * h,) : (K0f * h, k1), nst=nst, integrator_order=2)
    twin = MultipoleSpec(L=1.0, h=h, b0=(b0f + K0f) * h, kn=k1 == 0 ? () : (0.0, k1), nst=nst, integrator_order=2)
    push!(instances, ("G2o2", 2, "h=$h nst=$nst k1=$k1 $lab", spec, twin))
end
for (label, kw) in (("angle=1.2 k1=1.0 nst=1", (; L=1.0, angle=1.2, k1=1.0, nst=1)),
                    ("angle=0.5 k1=2.0 nst=1", (; L=1.0, angle=0.5, k1=2.0, nst=1)),
                    ("angle=0.3 L=3 k1=0.5 nst=2", (; L=3.0, angle=0.3, k1=0.5, nst=2)),
                    ("angle=1.0 nst=1 dipole", (; L=1.0, angle=1.0, nst=1))), err in (0.0, 1.0e-6, -1.0e-4)
    push!(instances, ("G3o2", 2, "$label kn1=$err", SBendSpec(; kw..., kn=(err,), integrator_order=2, bend_fringe=false),
                      SBendSpec(; kw..., integrator_order=2, bend_fringe=false)))
end
# FX1's builders (docs/history/designs_at_compile_2026_12_10_evidence/probes/FX1/probes/lib.jl), order 2 only
dkspec(; angle, nst, k1, kfac, order) = (h = angle; MultipoleSpec(L=1.0, h=h, kn=k1 == 0 ? (kfac * h,) : (kfac * h, k1), nst=nst, integrator_order=order))
exspec(; angle, nst, k1, kfac, order) = (h = angle; MultipoleSpec(L=1.0, h=h, b0=kfac * h, kn=k1 == 0 ? () : (0.0, k1), nst=nst, integrator_order=order))
for (g, kfacs) in (("FX1a", (0.5, 0.6, 0.8, 1.0, 1.2, 1.4, 1.5)), ("FX1b", (0.95, 0.99, 0.999, 1.001, 1.01, 1.05))),
    order in (2,), angle in (0.01, 0.03, 0.1, 0.2, 0.3, 0.45, 0.6, 0.8, 1.0, 1.2, 1.4), nst in (1, 2, 3, 4, 6, 8),
    k1 in (-3.0, -2.0, -1.0, -0.3, 0.0, 0.3, 1.0, 2.0, 3.0), kfac in kfacs
    kw = (; angle, nst, k1, kfac, order)
    push!(instances, (g, order, "angle=$angle nst=$nst k1=$k1 kfac=$kfac", dkspec(; kw...), exspec(; kw...)))
end
# U7's independent grids (order 2)
for L in (0.5, 2.0), angle in (0.1, 0.25, 0.4, 0.55, 0.7, 0.9, 1.1, 1.3, 1.5), nst in (1, 2, 3, 5, 7, 10, 12, 16),
    k1 in (-3.0, -1.5, -0.5, 0.0, 0.5, 1.5, 3.0), d in (-1.0e-1, -3.0e-2, -1.0e-2, -1.0e-3, 1.0e-3, 1.0e-2, 3.0e-2, 1.0e-1)
    h = angle / L
    K0 = h * (1 + d)
    spec = MultipoleSpec(L=L, h=h, kn=k1 == 0 ? (K0,) : (K0, k1), nst=nst, integrator_order=2)
    twin = MultipoleSpec(L=L, h=h, b0=K0, kn=k1 == 0 ? () : (0.0, k1), nst=nst, integrator_order=2)
    push!(instances, ("IG2a", 2, "L=$L angle=$angle nst=$nst k1=$k1 d=$d", spec, twin))
end
for L in (0.5, 1.0, 2.0), angle in (0.1, 0.25, 0.4, 0.55, 0.7, 0.9, 1.1, 1.3, 1.5), nst in (1, 2, 3, 5, 7, 10, 12, 16),
    k1 in (-3.0, -1.5, -0.5, 0.0, 0.5, 1.5, 3.0), face in (0.0, 0.5)
    mk(model) = SBendSpec(L=L, angle=angle, k1=k1, e1=face * angle, e2=face * angle, nst=nst, integrator_order=2, bend_model=model)
    push!(instances, ("IG2b", 2, "L=$L angle=$angle nst=$nst k1=$k1 face=$face", mk(:drift_kick), mk(:exact)))
end
