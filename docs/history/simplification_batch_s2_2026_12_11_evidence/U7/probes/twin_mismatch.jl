# U7 probe (2026-12-11): FX1b's order-2 silent losses at K0 = 1.001 h with a strong defocusing gradient (k1 -2, -3)
# are "silent losses" because their `:exact` twin (b0 = 1.001 h, kn = (0, k1)) keeps the probe 100 passes, while the
# twin at K0 = h (b0 = h) loses it at pass 9 to 10, as a horizontally defocusing element repeated alone must. Here: the
# one-pass traces (cos mu per plane, central differences on the axis and about the twin's own one-pass image of the
# axis), the on-axis particle's first passes, and the probe's loss under each twin, for b0 / h = 1, 1.0001, 1.001,
# 1.01 at angle 1.0, nst 8, k1 -2 (order 2 and 4) and angle 1.2, nst 6, k1 -3.
# run: jl-U7 --project=. twin_mismatch.jl > out/twin_mismatch.out   (base tree 7931719)
include(joinpath(@__DIR__, "lib.jl"))
function cosmu(op; at=zeros(6))
    d = 1.0e-7
    J = zeros(4, 4)
    for j in 1:4
        vp = copy(at); vm = copy(at); vp[j] += d; vm[j] -= d
        a = pass(op, Tuple(vp)); b = pass(op, Tuple(vm))
        for i in 1:4
            J[i, j] = (a[i] - b[i]) / (2d)
        end
    end
    return (J[1, 1] + J[2, 2]) / 2, (J[3, 3] + J[4, 4]) / 2
end
function lostat(op, n; v=(1.0e-4, 0.0, 1.0e-4, 0.0, 0.0, 0.0))
    for k in 1:n
        v = pass(op, v)
        (all(isfinite, v) && abs(v[1]) <= 1 && abs(v[3]) <= 1) || return k
    end
    return 0
end
for (angle, nst, k1) in ((1.0, 8, -2.0), (1.2, 6, -3.0)), order in (2, 4), f in (1.0, 1.0001, 1.001, 1.01)
    ex = bare(build(MultipoleSpec(L=1.0, h=angle, b0=f * angle, kn=(0.0, k1), nst=nst, integrator_order=order)))
    v = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
    trail = String[]
    for k in 1:12
        v = pass(ex, v)
        k in (1, 2, 4, 8, 12) && push!(trail, @sprintf("%d:(%+.2e,%+.2e)", k, v[1], v[2]))
    end
    @printf("angle=%.1f nst=%d k1=%+.1f order=%d b0/h=%-7g route=%-5s cos mu (x, y) on axis (%+.6f, %+.6f)  probe lost %3d  on-axis particle x,px %s\n",
            angle, nst, k1, order, f, route(ex), cosmu(ex)..., lostat(ex, 100), join(trail, " "))
end
