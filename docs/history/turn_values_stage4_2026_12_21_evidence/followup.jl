using Octopus,Test
struct Hit <: Octopus.AbstractBeamAction
    hits::Base.RefValue{Int}
end
Octopus.apply_action!(a::Hit,c::TrackingContext,r)=(a.hits[]+=1;nothing)
struct Refuse <: Octopus.AbstractBeamObserver end
Octopus.prepare_observer!(::Refuse,r)=throw(ArgumentError("refuse setup"))
@testset "Follow-up" begin
    @testset "Late setup failure" begin
        p=CPUThreadsExecutionPolicy(threads=1)
        b(i)=Beam(16,p,Float64;rng_id=i,reference=ReferenceParticle(:proton;E0=2.5e9),npart=1e10,emit=(1e-8,1e-8,1e-4))
        q=DriftSpec(L=1.,x_pitch=TurnValue([1e-3];name="pitch"))
        t=StrongStrongTask((q,ScheduledObserver(Refuse())),(DriftSpec(L=1.),);
              policy=p,artifact=RunArtifact(storage=:memory,machine_snapshot=false))
        @test_throws "refuse setup" execute!(t,b(481),b(482);turns=1)
        plan=t.runtime_entries_cache1[][1].turn_plan
        @test plan.row.values == plan.row.nominal
        @test all(b -> b.cell.value === b.base,plan.bindings)
    end
    @testset "First predicate" begin
        calls,hits=Ref(0),Ref(0)
        p=CUDAExecutionPolicy()
        a=ScheduledAction(Hit(hits),PredicateSchedule(c->((calls[]+=1)==1)))
        t=TrackingTask((DriftSpec(L=1.),a);policy=p,artifact=RunArtifact(storage=:memory,machine_snapshot=false))
        execute!(t,Phase6DRep(ntuple(i -> Octopus.CUDA.zeros(Float64,16),6)...);turns=1)
        @test (calls[],hits[]) == (1,1)
    end
end
