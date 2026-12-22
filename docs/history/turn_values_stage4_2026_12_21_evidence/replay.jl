using Octopus, Test
@testset "Invalid first placement leaves replay intact" begin
    for pair in (false,true)
        policy=CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=7)
        make()=Beam(17,policy,Float32;reference=ReferenceParticle(:proton;E0=2.5e9),npart=1e10,emit=(1e-8,1e-8,1e-4))
        art=RunArtifact(;storage=:memory,append=true,machine_snapshot=false,record_turn_values=true)
        task(x)=begin
            line=(DriftSpec{Float32}(L=.1,x_offset=x),)
            pair ? StrongStrongTask((DriftSpec{Float32}(L=.1),),line;policy,artifact=art,loss_report=false) :
                   TrackingTask(line;policy,artifact=art,loss_report=false)
        end
        beams=pair ? (make(),make()) : (make(),)
        execute!(task(1e-6*TURN),beams...;turns=2)
        original=read(TaskOutput(art),:execution)
        trial=task(TurnValue([1e100];name="offset"))
        @test_throws "x_offset" execute!(trial,beams...;start_turn=0)
        @test only(read(TaskOutput(art),:execution).current_turn)==1
        @test only(turn_value_provenance(art)).rows==2
    end
end
