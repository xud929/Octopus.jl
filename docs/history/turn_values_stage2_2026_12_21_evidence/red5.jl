using Octopus,Test
const O=Octopus
struct Move <: O.AbstractBeamAction
    c::Any
    x::Any
end
function O.apply_action!(a::Move,ctx::TrackingContext,rep)
    ctx.turn == 1 && O.set_param!(a.c,:phase,(a.x+WhiteNoise(.01;rng_id=89642,lane=1),))
    nothing
end
@testset "binding" begin
    c=ThinCrabCavitySpec{1}(394e6;name="C",strengthX=(1e-4,),phase=(TURN,))
    s=BeamLine("S",c;x_offset=1e-4); r=BeamLine("R",s,s); t=TrackingTask(r)
    O._runtime_entries(t)
    @test getproperty.(O._turn_plan(t).columns,:name) == getproperty.(placement_table(r),:path)
    t=TrackingTask((compile_runtime(DriftSpec(L=.1)),ThinCrabCavitySpec{1}(394e6;phase=(TURN,))))
    O._runtime_entries(t)
    @test only(O._turn_plan(t).columns).index == 2
    set_global_rng!(seed=5,method=:philox)
    spec=SpectralNoise(.001,(.25,.5),:flat;rng_id=89643,turns=128)
    c=ThinCrabCavitySpec{1}(394e6;phase=(spec,))
    r=LumpedRadSpec{Float64}(;damping_turns=(100.,100.,100.),beta=(1.,1.,1.),alpha=(0.,0.,0.),emit=(1e-9,1e-9,1e-6),rng_id=89643)
    t=TrackingTask((c,r))
    execute!(t,Phase6DRep((zeros(2) for _ in 1:6)...);turns=2)
    @test isempty(t.reported_sharing)
    fresh(id,q,m,E) = Beam(64,CPUThreadsExecutionPolicy(threads=1),Float64;rng_id=id,charge=q,mc2=m,E0=E,emit=(1e-8,1e-9,1e-4),npart=1e10)
    spec=SpectralNoise(.001,(1/128,.4),:flat;rng_id=89641,turns=128,lane=1)
    b=BPMObserver("b";rng_id=89641,x_noise=1e-6)
    c=ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(spec,))
    t=StrongStrongTask((c,b,b),(DriftSpec(L=.1),))
    execute!(t,fresh(1,-1.,EMASS_EV,1e10),fresh(2,1.,PMASS_EV,275e9);turns=2)
    @show b.turns
    @test length(t.reported_sharing)==1
    x=WhiteNoise(.01;rng_id=89642,lane=1)
    y=WhiteNoise(.01;rng_id=89642,lane=2)
    c=ThinCrabCavitySpec{1}(394e6;strengthX=(1e-4,),phase=(x+y,))
    en = @knob tv2.energy = TurnProgram([2.5e9,2.51e9,2.52e9])
    ref=ReferenceParticle(:proton; E0=en)
    t=TrackingTask((c,);reference_program=ref,policy=CPUThreadsExecutionPolicy(threads=1),hooks=(Move(c,x),))
    @test_throws "provenance" execute!(t,fresh(4,1.,PMASS_EV,2.5e9);turns=2)
end
