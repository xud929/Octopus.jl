using Octopus, Test
struct MoveU3 <: Octopus.AbstractBeamAction
    d::ElementSpec
end
Octopus.apply_action!(o::MoveU3,ctx,rep)=(set_param!(o.d,:L,2.);nothing)
@testset "clock checks" begin
 E=@knob u1s.E=TurnProgram([3.75e9,5e9])
 r=ReferenceParticle(;charge=1,mc2=3e9,E0=E)
 line=(DriftSpec(L=-3.),ThinAcceleratingCavitySpec(1e8;voltage=1.25e9),DriftSpec(L=4.),ThinRFCavitySpec(;harmon=1,voltage=1e6))
 t=TrackingTask(line;reference_program=r)
 @test_throws "time of flight" Octopus._runtime_entries(t)
 e=@knob u3.e=TurnProgram([2.5e9,2.6e9])
 r=ReferenceParticle(:proton;E0=e)
 d=DriftSpec(L=1.)
 a=RunArtifact(storage=:memory)
 t=TrackingTask((d,ScheduledObserver(MomentObserver(name="mid",orders=1)),ThinAcceleratingCavitySpec(1e9;voltage=1e8));reference_program=r,artifact=a,hooks=(MoveU3(d),))
 @test_throws "survey" execute!(t,Phase6DRep(ntuple(i->zeros(1),6)...))
 if t.next_turn[] == 1
    @show t.runtime_entries_cache[][6].circumference read(TaskOutput(a),:moments;name="mid").s
 end
end
