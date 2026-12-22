using Octopus
@show pathof(Octopus)
struct LocalRetune{F} <: Octopus.AbstractBeamAction
    change::F
end
function Octopus.apply_action!(a::LocalRetune,ctx::TrackingContext,rep)
    ctx.turn == 1 && a.change()
    return nothing
end
cpu = CPUThreadsExecutionPolicy(threads=1)
pair(r) = ntuple(i->Beam(20,cpu,Float64;reference=r,npart=1e9,emit=(1e-8,2e-8,1e-6),rng_id=35100+i),2)
let
    p = @knob u2probe.p = TurnProgram([2.5e9,2.6e9,2.7e9])
    r = ReferenceParticle(:proton; E0=p)
    a,b = pair(r)
    holder = Ref{StrongStrongTask}()
    hook = LocalRetune(() -> begin
        @knob u2probe.p = TurnProgram([2.5e9,2.6e9,3.7e9])
        configuration_report(holder[],a,b)
    end)
    t = holder[] = StrongStrongTask((hook,), (DriftSpec(L=1.),);
                         policy=cpu, reference_programs=(r,nothing))
    audit = with_execution_audit(() -> execute!(t,a,b;turns=2))
    rec = only(x.values for x in execution_receipts(audit)
               if x.consumer === :turn_values && x.values.beam == 1)
    @show rec.reference_program.E0_last a.reference.E0
end
let
    p = @knob u2probe.p = TurnProgram([2.5e9,2.6e9,2.7e9,2.8e9])
    r = ReferenceParticle(:proton; E0=p)
    a,b = pair(r)
    s = @knob u2probe.s = 1e-4
    hook = LocalRetune(()->set_knob!("u2probe.s",2.e-4))
    t = StrongStrongTask((hook,),(CorrectorSpec(hkick=s),);policy=cpu,reference_programs=(r,nothing))
    before = copy(b.rep.px)
    execute!(t,a,b;turns=3)
    @show extrema(b.rep.px .- before)
end
