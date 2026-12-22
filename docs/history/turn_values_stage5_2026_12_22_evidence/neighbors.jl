using Octopus, Test
struct SpoilLengthAtTurn <: Octopus.AbstractBeamObserver
    spec::ElementSpec
end
Octopus.observe!(o::SpoilLengthAtTurn, ctx, rep) = (set_param!(o.spec,:L,"spoiled"); nothing)
e=@knob u3.e=TurnProgram([2.5e9,2.6e9])
r=ReferenceParticle(:proton;E0=e)
cpu=CPUThreadsExecutionPolicy(threads=1)
make(v)=ThinAcceleratingCavitySpec(1e9;voltage=v)
@testset "admission" begin
 t=TrackingTask((make(1e6),);reference_program=r,policy=cpu)
 a=with_execution_audit() do
    @test_throws "do not close" execute!(t,Phase6DRep(ntuple(i->zeros(1),6)...))
 end
 @test isempty([x.consumer for x in execution_receipts(a) if x.consumer in (:tracking_output,:tracking_turn_timing,:tracking_line_binding)])
 for i in (RFCavitySpec(;frequency=1e8,voltage=1e6,L=.3),CrabCavitySpec(;frequency=1e8,voltageX=1e6,L=.3))
    op=compile_runtime(i;reference=ReferenceParticle(:proton;E0=2.5e9))
    h=TrackingTask((make(1e8),op);reference_program=r,policy=cpu)
    @test_throws "spec" Octopus._runtime_entries(h)
 end
 mktempdir() do dir
    path=joinpath(dir,"tail.h5")
    d=DriftSpec(L=1.0)
    t=TrackingTask((d,make(1e8));hooks=(SpoilLengthAtTurn(d),),artifact=path,reference_program=r,policy=cpu)
    b=Beam(8,cpu,Float64; reference=r,npart=1e10,emit=(1e-8,1e-8,1e-4))
    @test_throws MethodError execute!(t,b)
    row=read(TaskOutput(path),:beam_references)
    @test row.completed == [0]
    @test row.current_value == [b.reference.E0] == [2.5e9]
 end
end
