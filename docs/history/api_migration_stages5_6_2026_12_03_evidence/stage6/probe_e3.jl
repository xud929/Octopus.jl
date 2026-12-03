using Octopus
const O = Octopus
cpu = CPUThreadsExecutionPolicy(threads=1)
@knob rp6e.E0 = 2.5e9
ref = ReferenceParticle(:proton; E0=@knob_expr(rp6e.E0))
program = [2.5e9 + 1.0e5 * i for i in 0:3]
beam() = (set_global_rng!(seed=123456789, method=:philox);
    Beam(16, cpu, Float64; reference=ReferenceParticle(:proton; E0=2.5e9), npart=1.0e10, sigma=(1.0e-4, 5.0e-5, 1.0e-2), rng_id=61001))
q = QuadrupoleSpec(; L=0.4, k1=@knob_expr(1.0e-3 + 0 * rp6e.E0))
println("quad params: ", params(q))
task = TrackingTask((DriftSpec(L=100.0), q, ThinRFCavitySpec(; harmon=1, voltage=2.0e5), ReferenceRamp(program; reference=ref, name="rp6e")); policy=cpu, loss_report=false)
set_knob!("rp6e.E0", 2.5e9)
m = try; execute!(task, beam(); turns=2); "ACCEPTED"; catch e; sprint(showerror, e); end
println("m3 = ", m)
println("preparation = ", O._preparation(task))
# J's forced staircase + companion: the recompile count against the steps
@knob rp6j.E0 = 2.5e9
@knob rp6j.phi = asin(0.5)
refj = ReferenceParticle(:proton; E0=@knob_expr(rp6j.E0))
staircase = [2.5e9 + 1.0e5 * div(i, 3) for i in 0:11]
phis = synchronous_phase_program(staircase, 2.0e5)
println("phis = ", phis)
M = [1.0 0 0 0 0 0; 0 1.0 0 0 0 0; 0 0 1.0 0 0 0; 0 0 0 1.0 0 0; 0 0 0 0 1.0 -20.0; 0 0 0 0 0 1.0]
line = (DriftSpec(L=100.0), Linear6DSpec(matrix=M), QuadrupoleSpec(; L=0.4, k1=knob_expression("1.0e-3 + 0 * rp6j.E0")),
        ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=@knob_expr(rp6j.phi), reference=refj),
        ReferenceRamp(staircase; reference=refj, name="rp6j", companions=("rp6j.phi" => phis,)))
for phi0 in (asin(0.5), phis[1])
    set_knob!("rp6j.E0", 2.5e9); set_knob!("rp6j.phi", phi0)
    b = (set_global_rng!(seed=123456789, method=:philox);
         Beam(32, cpu, Float64; reference=ReferenceParticle(:proton; E0=2.5e9), npart=1.0e10, sigma=(1.0e-4, 5.0e-5, 1.0e-2), rng_id=61072))
    audit = ExecutionAudit()
    with_execution_audit(audit) do
        execute!(TrackingTask(line; policy=cpu, loss_report=false), b; turns=12)
    end
    rr = only(r for r in execution_receipts(audit) if r.consumer === :reference_ramp).values
    rc = only(r for r in execution_receipts(audit) if r.consumer === :reference_ramp_recompiles).values
    println("phi0 = ", phi0, "  route = ", rr.route, "  steps = ", rr.steps, "  recompiles = ", rc.recompiles)
end
