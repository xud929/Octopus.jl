# R1 probe: one task-level recompile (`_runtime_entries` after a knob move: what the ReferenceRamp's recompile
# route and every knob-scan execute! pay), the combined-function arc + RF, base vs new; min / median of 20.
using Octopus
const O = Octopus
@knob r1c.k1 = 0.9
ang = 2pi / 32
for bm in (:exact, :drift_kick)
    QF = QuadrupoleSpec(L=0.5, k1=@knob_expr(r1c.k1), nst=4, integrator_order=4)
    QD = QuadrupoleSpec(L=0.5, k1=-0.9, nst=4, integrator_order=4)
    S = SextupoleSpec(L=0.2, k2=2.0, nst=2, integrator_order=4)
    B = SBendSpec(L=2.0, angle=ang, k1=-0.05, k2=0.3, nst=4, integrator_order=4, e1=ang / 2, e2=ang / 2,
                  fint1=0.5, fint2=0.5, hgap1=0.02, hgap2=0.02, bend_model=bm)
    D = DriftSpec(L=0.4)
    line = BeamLine("RING", [BeamLine("CELL", QF, D, S, D, B, D, QD, D, S, D, B, D) for _ in 1:16]...)
    task = TrackingTask(line; policy=CPUThreadsExecutionPolicy(threads=4), loss_report=false)
    rep = Phase6DRep(zeros(8), zeros(8), zeros(8), zeros(8), zeros(8), zeros(8))
    O._runtime_entries(task, rep)
    ts = Float64[]
    for i in 1:21
        set_knob!("r1c.k1", 0.9 + 1e-6 * i)
        push!(ts, @elapsed O._runtime_entries(task, rep))
    end
    sort!(ts)
    set_knob!("r1c.k1", 0.95); a = @allocated O._runtime_entries(task, rep)
    println("RECOMPILE ", bm, " min ", ts[1], " median ", ts[11], " s, allocated ", a, " bytes")
end
