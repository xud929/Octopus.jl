# FX2 probe: the costs R1's probes measure, at values never compiled before (every formation a memo miss):
# (a) one task-level recompile of R1's arc after a knob that moves the BENDS' k1 (the 32 bends share it, so on a
#     memoizing tree they form once per recompile, not 32 times); min / median of 21;
# (b) R1's cell objective: gradient and Hessian at a fresh point each call (p0 + i * 1e-7), min of 5;
# (c) the same cell with the bend on the drift-kick body (bend_model = :drift_kick).
using Octopus, ForwardDiff, Printf
const O = Octopus
@knob fx2b.k1 = -0.05
ang = 2pi / 32
for bm in (:exact, :drift_kick)
    QF = QuadrupoleSpec(L=0.5, k1=0.9, nst=4, integrator_order=4)
    QD = QuadrupoleSpec(L=0.5, k1=-0.9, nst=4, integrator_order=4)
    S = SextupoleSpec(L=0.2, k2=2.0, nst=2, integrator_order=4)
    B = SBendSpec(L=2.0, angle=ang, k1=@knob_expr(fx2b.k1), k2=0.3, nst=4, integrator_order=4, e1=ang / 2, e2=ang / 2,
                  fint1=0.5, fint2=0.5, hgap1=0.02, hgap2=0.02, bend_model=bm)
    D = DriftSpec(L=0.4)
    line = BeamLine("RING", [BeamLine("CELL", QF, D, S, D, B, D, QD, D, S, D, B, D) for _ in 1:16]...)
    task = TrackingTask(line; policy=CPUThreadsExecutionPolicy(threads=4), loss_report=false)
    rep = Phase6DRep(zeros(8), zeros(8), zeros(8), zeros(8), zeros(8), zeros(8))
    O._runtime_entries(task, rep)
    ts = Float64[]
    for i in 1:21
        set_knob!("fx2b.k1", -0.05 + 1e-7 * i * (bm === :exact ? 1 : -1))
        push!(ts, @elapsed O._runtime_entries(task, rep))
    end
    sort!(ts)
    set_knob!("fx2b.k1", -0.0512); a = @allocated O._runtime_entries(task, rep)
    @printf("FRESH RECOMPILE (bends' knob) %-10s min %.5f median %.5f s, allocated %d bytes\n", bm, ts[1], ts[11], a)
end
u = [1.0e-3, 1.0e-4, -0.5e-3, 2.0e-4, 0.0, 1.0e-3]
for bm in (:exact, :drift_kick)
    obj(p) = begin
        line = (QuadrupoleSpec(L=0.4, k1=p[1], nst=4), DriftSpec(L=0.6),
                SBendSpec(L=1.1, h=p[2], b0=p[2], k1=0.3, e1=0.05, e2=0.05, nst=4, integrator_order=4, bend_model=bm),
                DriftSpec(L=0.6))
        o = foldl((c, e) -> compile_runtime(e)(c...), line; init=Tuple(eltype(p).(u)))
        o[1]^2 + o[3]^2
    end
    p0 = [1.7, 0.18]
    ForwardDiff.gradient(obj, p0); ForwardDiff.hessian(obj, p0)
    k = Ref(0)
    fresh() = (k[] += 1; p0 .+ 1.0e-7 * k[])
    tg = minimum(@elapsed(ForwardDiff.gradient(obj, fresh())) for _ in 1:5)
    th = minimum(@elapsed(ForwardDiff.hessian(obj, fresh())) for _ in 1:5)
    tf = minimum(@elapsed(obj(fresh())) for _ in 1:5)
    tgs = minimum(@elapsed(ForwardDiff.gradient(obj, p0)) for _ in 1:5)
    @printf("FRESH DUAL cell %-10s: plain %.6f s, gradient %.6f s, hessian %.6f s (gradient at a repeated point %.6f s)\n",
            bm, tf, tg, th, tgs)
end
