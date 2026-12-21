using Octopus,Test
const O=Octopus
struct ChangeKey <: O.AbstractBeamAction end
function O.apply_action!(a::ChangeKey,ctx::TrackingContext,rep)
    if ctx.turn==1
        set_global_rng!(seed=6,method=:splitmix)
        set_knob!("u3.scale",2.)
    end
    nothing
end
@testset "admitted seed" begin
    set_global_rng!(seed=5,method=:philox)
    k=@knob u3.scale=1.
    e=@knob u3.energy=TurnProgram([2.5e9,2.51e9,2.52e9])
    ref=ReferenceParticle(:proton;E0=e)
    cpu=CPUThreadsExecutionPolicy(threads=1)
    c=ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(k*WhiteNoise(.01;rng_id=89642),))
    t=TrackingTask((c,);reference_program=ref,policy=cpu,hooks=(ChangeKey(),))
    b=Beam(16,cpu,Float64;reference=ref,npart=1e10,emit=(1e-8,1e-9,1e-4),rng_id=61001)
    a=with_execution_audit(()->execute!(t,b;turns=2))
    r=only(r.values for r in execution_receipts(a) if r.consumer===:turn_values)
    @test [(s.seed,s.method) for s in r.source_metadata if s.kind===:white] == [(5,:philox)]
end
