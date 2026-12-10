# R2: the drift-kick composed body against the plain body (the base's), both in 256 bits with every
# Float64-grade series in closed form (R1's override), on instances R1/DK/FXR did not run.
include(joinpath(@__DIR__, "far.jl"))
include("/tmp/claude-octopus-s9b/R1/probes/override.jl")
dk(; L=1.0, angle=0.1, nst=3, order=4, kw...) = SBendSpec(; L=L, angle=angle, nst=nst, integrator_order=order, bend_model=:drift_kick, bend_fringe=false, kw...)
extreme = [(0.0, 0.0, 0.0, 0.0, 0.0, 0.3), (0.0, 0.0, 0.0, 0.0, 0.0, -0.3), (1e-3, 0.3, 0.0, 0.0, 0.0, 0.0),
           (-1e-3, -0.3, 1e-3, 0.2, 0.01, -0.2), (0.0, 0.6, 0.0, 0.0, 0.0, -0.25), (0.02, 0.0, -0.02, 0.0, 0.0, 0.0),
           (-0.0, -0.0, -0.0, -0.0, -0.0, -0.0), (1e-12, 1e-14, 0.0, 0.0, 0.0, 1e-13)]
beams = [("point", beam(200, (1.0, 1.0))), ("x100", beam(200, (100.0, 20.0))), ("extreme", extreme)]
cases = [("skew a0.3 nst3 k1s 1", dk(angle=0.3, k1s=1.0)), ("sext a1.2 nst6 k2 30", dk(angle=1.2, nst=6, k2=30.0)),
         ("g0 a1.0 nst1 k1 -1", dk(angle=1.0, nst=1, k1=-1.0)), ("o2 a1.2 nst2 k1 3", dk(angle=1.2, nst=2, order=2, k1=3.0)),
         ("h!=K0 o4 h0.1 K0 0.0501 k1 0.5", SBendSpec(L=1.0, h=0.1, b0=0.0, kn=(0.0501, 0.5), nst=3, integrator_order=4)),
         ("h!=K0 o4 h0.1 K0 0.1499 ks1", MultipoleSpec(L=1.0, h=0.1, kn=(0.1499,), ks=(0.0, 0.2), nst=2, integrator_order=4)),
         ("neg h o4 a-0.3 nst3 k1 1", dk(angle=-0.3, k1=1.0)), ("L 2.5 o4 a0.5 nst4 k1 0.2", dk(L=2.5, angle=0.5, nst=4, k1=0.2)),
         ("curved_order 1 o4 a0.3 k1 1", dk(angle=0.3, k1=1.0, curved_order=1)),
         ("faces+fint o4 a0.2 k1 0.4 e 0.07", SBendSpec(L=1.0, angle=0.2, k1=0.4, nst=3, integrator_order=4, bend_model=:drift_kick, e1=0.07, e2=-0.03, fint1=0.4, hgap1=0.03))]
for (lbl, sp) in cases
    op = compile_runtime(O._cross_backend_in_precision(sp, BigFloat))
    route = typeof(op).parameters[end]
    for (bl, vin) in beams
        worst = 0.0; nd = 0; mismatch = 0
        for v in vin
            a = op(big.(v)...); b = plain(op)(big.(v)...)
            fa = all(isfinite, a); fb = all(isfinite, b)
            fa != fb && (mismatch += 1)
            (fa && fb) || (nd += 1; continue)
            for k in 1:5
                s = max(abs(b[k]), big(1e-300))
                worst = max(worst, Float64(abs(a[k] - b[k]) / max(maximum(abs(Float64(w[k])) for w in vin), 1e-300)))
            end
        end
        println(rpad(lbl, 34), " route ", rpad(route, 11), rpad(bl, 8), " worst |composed-plain|/scale ", round(worst; sigdigits=3),
                "  dead ", nd, "/", length(vin), "  loss mismatch ", mismatch)
    end
end
