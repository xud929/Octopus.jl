using Octopus
const O=Octopus
const policy=CPUThreadsExecutionPolicy()
beam()=Beam(32,policy,Float64;reference=ReferenceParticle(:proton;E0=2.5e9),npart=1e10,
             emit=(1e-4,5e-5,.01).^2,rng_id=62233)
function scales()
    for mode in (:raw, :physics, :placed)
        k=ThinStrongBeam(O._thin_strong_beam_spec(;kbb=1e-9,beta=(1.,1.),sigma=(.001,.001)))
        g=GaussianStrongBeamSpec(;thin=k, ns=3, sigz=TurnValue([.01,.02];name="width"),name="g")
        try
            line = if mode === :placed
                with_overrides(Lattice(BeamLine("L",[g])),"L/g"=>(charge=-1.,npart=1.e11))
            else
                if mode === :raw
                    set_param!(g,:kbb,TurnValue([5e-9,6e-9];name="borrow"))
                else
                    set_param!(g,:charge,-1.)
                    set_param!(g,:npart,1.e11)
                end
                (g,)
            end
            execute!(TrackingTask(line;policy),beam();turns=2)
            println(mode," accepted ",k.kbb)
        catch e
            println(mode," refused ",k.kbb," ",sprint(showerror,e))
        end
        flush(stdout)
    end
end
mutable struct ReadHandle <: AbstractBeamObserver
    beam::Any
    seen::Vector{Symbol}
end
O.prepare_observer!(o::ReadHandle,e)=(o.beam=only(O._strong_beams_of(e));nothing)
O.observe!(o::ReadHandle,ctx,rep)=(push!(o.seen,O._field_name(o.beam.field_evaluator));nothing)
struct Change{F} <: AbstractBeamAction
    at::Int
    f::F
end
O.apply_action!(o::Change,ctx,rep)=(ctx.turn==o.at && o.f();nothing)
function rebind()
    energy=@knob gcheck.energy = TurnProgram(fill(2.5e9,5))
    ref=ReferenceParticle(:proton;E0=energy)
    for at in (0,1), saved in (false,true)
        g=GaussianStrongBeamSpec(;ns=1,kbb=1.e-9,beta=(1.,1.),sigma=(.001,.001))
        obs=ReadHandle(nothing,Symbol[])
        change=Change(at,()->set_param!(g,:field_evaluator,:quadrature))
        art=saved ? RunArtifact(;storage=:memory) : nothing
        task=TrackingTask((g,);policy,reference_program=ref,artifact=art,hooks=(change,obs))
        try
            audit=with_execution_audit(()->execute!(task,beam();turns=3))
            log=[r.values.field_evaluator for r in execution_receipts(audit) if r.consumer===:gaussian_field]
            rows=saved ? read(TaskOutput(art),:gaussian_fields).actual : []
            println((;at,saved,obs.seen,log,rows))
        catch e
            println((;at,saved,obs.seen,error=sprint(showerror,e)))
        end
        flush(stdout)
    end
end
for scale in (1.,1e153,1e-155)
    println("tail ",scale," ",scale .* gaussian_beambeam_kick(1.01scale,scale,10scale,10scale))
end
scales()
rebind()
