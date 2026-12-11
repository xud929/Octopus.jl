# R1 probe: the per-turn cost of a ReferenceRamp on its RECOMPILE route (a magnet strength reading the ramp's
# knob: the whole line recompiles at every step of a linear program, one step per turn), base vs new, on the
# combined-function arc (192 elements, 32 bends) + an RF cavity, CPU 4 threads, 2000 particles; the same line
# without the ramp as the control.
using Octopus
const O = Octopus
@knob r1r.E0 = 2.5e9
@knob r1r.k1 = 0.9
ref = ReferenceParticle(:proton; E0=@knob_expr(r1r.E0))
ang = 2pi / 32
k1 = knob_expression("r1r.k1 + 0 * r1r.E0")
QF = QuadrupoleSpec(L=0.5, k1=k1, nst=4, integrator_order=4)
QD = QuadrupoleSpec(L=0.5, k1=-0.9, nst=4, integrator_order=4)
S = SextupoleSpec(L=0.2, k2=2.0, nst=2, integrator_order=4)
B = SBendSpec(L=2.0, angle=ang, k1=-0.05, k2=0.3, nst=4, integrator_order=4, e1=ang / 2, e2=ang / 2,
              fint1=0.5, fint2=0.5, hgap1=0.02, hgap2=0.02)
D = DriftSpec(L=0.4)
cells = [BeamLine("CELL", QF, D, S, D, B, D, QD, D, S, D, B, D) for _ in 1:16]
cav = ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=asin(0.5), reference=ref)
turns = 40
program = [2.5e9 + 1.0e5 * i for i in 0:turns]
pol = CPUThreadsExecutionPolicy(threads=4)
mkbeam() = (set_global_rng!(seed=123456789, method=:philox);
            Beam(parse(Int, get(ENV, "FX2_NPART", "2000")), pol, Float64; reference=ReferenceParticle(:proton; E0=2.5e9), npart=1.0e10,
                 emit=(1.0e-4, 5.0e-5, 1.0e-2) .^ 2, rng_id=61001))
Octopus._design_memo_reset!()
for rep in 1:2
    for withramp in (false, true)
        set_knob!("r1r.E0", 2.5e9)
        line = withramp ? BeamLine("RING", cells..., cav, ReferenceRamp(program; reference=ref, name="r1r")) :
                          BeamLine("RING", cells..., cav)
        task = TrackingTask(line; policy=pol, loss_report=false)
        b = mkbeam(); execute!(task, b; turns=1)      # warm
        set_knob!("r1r.E0", 2.5e9)
        task = TrackingTask(line; policy=pol, loss_report=false)
        b = mkbeam()
        audit = ExecutionAudit()
        t = @elapsed with_execution_audit(audit) do
            execute!(task, b; turns=turns)
        end
        println("RAMP rep ", rep, " ramp ", withramp, " per-turn ", t / turns, " s ", Octopus._design_memo_stats())
    end
end
