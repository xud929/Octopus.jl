# U7 probe (2026-12-11): why C3o leaves 22 of IG2b's 60 order-2 silent losses silent. Every one has faces e1 = e2 =
# angle / 2 (a rectangular dipole). For a sample of them and their face-free siblings: the one-pass 4x4 traces
# (central differences on the axis, cos mu = trace / 2 per plane) of the drift-kick magnet and its `:exact` twin, the
# on-axis particle after one pass under both, and the probe's pass of loss under both (R1's rule, up to 400 passes).
# A magnet repeated alone whose |cos mu_x| is 1 within 1e-9 is at the edge of stability (a drift in x): any per-pass
# residual of the design orbit grows with the pass count and the probe's verdict reads that residual, not the step.
# run: jl-U7 --project=. faces.jl > out/faces.out   (base tree 7931719)
include(joinpath(@__DIR__, "lib.jl"))
function cosmu(op)
    d = 1.0e-7
    J = zeros(4, 4)
    for j in 1:4
        vp = zeros(6); vm = zeros(6); vp[j] = d; vm[j] = -d
        a = pass(op, Tuple(vp)); b = pass(op, Tuple(vm))
        for i in 1:4
            J[i, j] = (a[i] - b[i]) / (2d)
        end
    end
    return (J[1, 1] + J[2, 2]) / 2, (J[3, 3] + J[4, 4]) / 2
end
onaxis(op) = pass(op, (0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
function lostat(op, n)
    v = (1.0e-4, 0.0, 1.0e-4, 0.0, 0.0, 0.0)
    for k in 1:n
        v = pass(op, v)
        (all(isfinite, v) && abs(v[1]) <= 1 && abs(v[3]) <= 1) || return k
    end
    return 0
end
println(rpad("magnet (SBendSpec, order 2, k1 0)", 46), "  cos mu (x, y) drift-kick | :exact        on-axis after 1 pass (x, px) drift-kick | :exact        probe lost (dk, twin, 400 passes)")
for (L, angle, nst) in ((1.0, 0.25, 1), (1.0, 0.25, 2), (0.5, 0.4, 1), (1.0, 0.4, 2), (2.0, 0.1, 1), (1.0, 0.4, 10), (1.0, 0.1, 1),
                        (1.0, 0.4, 16), (1.0, 0.1, 16)), face in (0.0, 0.5)
    mk(model) = SBendSpec(L=L, angle=angle, nst=nst, e1=face * angle, e2=face * angle, integrator_order=2, bend_model=model)
    dk, ex = bare(build(mk(:drift_kick))), bare(build(mk(:exact)))
    cd, ce = cosmu(dk), cosmu(ex)
    od, oe = onaxis(dk), onaxis(ex)
    @printf("L=%.1f angle=%.2f nst=%2d face=%.1f   (%.12f, %.6f) | (%.12f, %.6f)   (%+.3e, %+.3e) | (%+.3e, %+.3e)   (%d, %d)\n",
            L, angle, nst, face, cd..., ce..., od[1], od[2], oe[1], oe[2], lostat(dk, 400), lostat(ex, 400))
end
