# FX2 probe: the per-bend compile cost by body (exact / drift-kick) and integrator order, both precisions:
# `compile_runtime` of one bend, min of 30, (a) the same spec each time (a memo would hit) and (b) a fresh
# value each time (the angle moved by i*1e-13 relative: every formation a miss); a straight quadrupole as the
# floor; a dual and a nested dual bend (fresh values).
using Octopus, ForwardDiff, Printf
const O = Octopus
ang = 2pi / 32
mk(T, bm, order, a; k = true) = O._cross_backend_in_precision(k ?
    SBendSpec(L=2.0, angle=a, k1=-0.05, k2=0.3, nst=4, integrator_order=order, e1=ang / 2, e2=ang / 2,
              bend_model=bm) :
    SBendSpec(L=2.0, angle=a, nst=4, integrator_order=order, e1=ang / 2, e2=ang / 2, bend_model=bm), T)
function tmin(f, n=30)
    f(0); minimum(@elapsed(f(i)) for i in 1:n)
end
# a value no earlier call compiled: a process-wide counter, steps of 1e-13 (Float64) and 1e-6 (Float32) relative
const FRESH = Ref(0)
fresh(T) = (FRESH[] += 1; ang * (1 + FRESH[] * (T === Float32 ? 1.0e-6 : 1.0e-13)))
for T in (Float64, Float32), bm in (:exact, :drift_kick), order in (2, 4), k in (true, false)
    same = tmin(i -> compile_runtime(mk(T, bm, order, ang; k)))
    fr = tmin(i -> compile_runtime(mk(T, bm, order, fresh(T); k)))
    @printf("BEND %-7s %-10s order %d %-6s compile same %8.1f us, fresh %8.1f us\n", T, bm, order,
            k ? "k1,k2" : "pure", same * 1e6, fr * 1e6)
end
q = QuadrupoleSpec(L=0.5, k1=0.9, nst=4, integrator_order=4)
@printf("QUAD compile %8.1f us\n", tmin(i -> compile_runtime(q)) * 1e6)
for order in (2, 4), bm in (:exact, :drift_kick)
    d1 = tmin(i -> compile_runtime(mk(Float64, bm, order, ForwardDiff.Dual(fresh(Float64), 1.0))), 10)
    d2 = tmin(i -> compile_runtime(mk(Float64, bm, order, ForwardDiff.Dual(ForwardDiff.Dual(fresh(Float64), 1.0), 1.0))), 10)
    @printf("DUALBEND %-10s order %d compile dual %8.1f us, nested %8.1f us\n", bm, order, d1 * 1e6, d2 * 1e6)
end
