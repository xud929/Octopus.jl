# U6: the grids' instances (grid, order, label, drift-kick spec, spec twin), shared by grids.jl and agree.jl
instances = Tuple{String,Int,String,Any,Any}[]
for a in (0.1, 0.2, 0.3, 0.45, 0.6, 0.8, 1.0, 1.2), k1 in (-3.0, -1.0, -0.3, 0.0, 0.3, 1.0, 3.0), nst in (1, 2, 3, 4, 6)
    mk(model) = SBendSpec(L=1.0, angle=a, k1=k1, nst=nst, integrator_order=4, bend_model=model, bend_fringe=false)
    push!(instances, ("G1", 4, "angle=$a k1=$k1 nst=$nst", mk(:drift_kick), mk(:exact)))
end
for h in (0.6, 0.8, 1.0, 1.2), nst in (1, 2), k1 in (0.0, 0.5, -0.5), (lab, b0f, K0f) in (
        ("f0", 0.0, 1.0), ("f0.25", 0.25, 0.75), ("f0.4", 0.4, 0.6), ("f0.5", 0.5, 0.5), ("f0.55", 0.55, 0.45),
        ("f0.6", 0.6, 0.4), ("f0.75", 0.75, 0.25), ("K0=0.45h", 0.0, 0.45), ("K0=0.3h", 0.0, 0.3))
    spec = MultipoleSpec(L=1.0, h=h, b0=b0f * h, kn=k1 == 0 ? (K0f * h,) : (K0f * h, k1), nst=nst, integrator_order=4)
    twin = MultipoleSpec(L=1.0, h=h, b0=(b0f + K0f) * h, kn=k1 == 0 ? () : (0.0, k1), nst=nst, integrator_order=4)
    push!(instances, ("G2", 4, "h=$h nst=$nst k1=$k1 $lab", spec, twin))
end
for (label, kw) in (("angle=1.2 k1=1.0 nst=1", (; L=1.0, angle=1.2, k1=1.0, nst=1)),
                    ("angle=0.5 k1=2.0 nst=1", (; L=1.0, angle=0.5, k1=2.0, nst=1)),
                    ("angle=0.3 L=3 k1=0.5 nst=2", (; L=3.0, angle=0.3, k1=0.5, nst=2)),
                    ("angle=1.0 nst=1 dipole", (; L=1.0, angle=1.0, nst=1))), err in (0.0, 1.0e-6, -1.0e-4)
    push!(instances, ("G3", 4, "$label kn1=$err", SBendSpec(; kw..., kn=(err,), integrator_order=4, bend_fringe=false),
                      SBendSpec(; kw..., integrator_order=4, bend_fringe=false)))
end
# FX1's builders (docs/history/designs_at_compile_2026_12_10_evidence/probes/FX1/probes/lib.jl)
dkspec(; angle, nst, k1, kfac, order) = (h = angle; MultipoleSpec(L=1.0, h=h, kn=k1 == 0 ? (kfac * h,) : (kfac * h, k1), nst=nst, integrator_order=order))
exspec(; angle, nst, k1, kfac, order) = (h = angle; MultipoleSpec(L=1.0, h=h, b0=kfac * h, kn=k1 == 0 ? () : (0.0, k1), nst=nst, integrator_order=order))
for (g, kfacs) in (("FX1a", (0.5, 0.6, 0.8, 1.0, 1.2, 1.4, 1.5)), ("FX1b", (0.95, 0.99, 0.999, 1.001, 1.01, 1.05))),
    order in (4, 2), angle in (0.01, 0.03, 0.1, 0.2, 0.3, 0.45, 0.6, 0.8, 1.0, 1.2, 1.4), nst in (1, 2, 3, 4, 6, 8),
    k1 in (-3.0, -2.0, -1.0, -0.3, 0.0, 0.3, 1.0, 2.0, 3.0), kfac in kfacs
    kw = (; angle, nst, k1, kfac, order)
    push!(instances, (g, order, "angle=$angle nst=$nst k1=$k1 kfac=$kfac", dkspec(; kw...), exspec(; kw...)))
end
