using Octopus,Test
@show pathof(Octopus)
@testset "Failure between first refresh and writer admission" begin
    program = @knob admission.energy = TurnProgram([2.5e9,2.6e9])
    r = ReferenceParticle(:proton;E0=program)
    p = CPUThreadsExecutionPolicy(threads=1,turn_value_buffer=7)
    beams = ntuple(i -> Beam(12,p,Float64;reference=r,npart=1.e9,rng_id=61320+i),2)
    before = map(b -> map(copy,coordinate_arrays(b)),beams)
    mktempdir() do dir
        file = joinpath(dir,"reject.h5")
        # Create an incompatible, valid file and refuse the first
        # continuation after both bindings have been refreshed.
        execute!(StrongStrongTask((),();artifact=file,policy=p),beams...;turns=0)
        original=read(file)
        ip = StrongStrongCollision(:extra)
        generator=TurnValue((n*1.e-7 for n in 1:4);name="step",nominal=0.)
        line=(CorrectorSpec(hkick=generator),ip)
        a=RunArtifact(file;append=true,record_turn_values=true)
        task=StrongStrongTask(line,line;policy=p,reference_programs=(r,r),artifact=a)
        err=try execute!(task,beams...); nothing catch ex; ex end
        @show err
        @test err isa ArgumentError
        @test read(file)==original
        @test task.next_turn[]==0 && isempty(task.turn_streams.committed)
        @test before==map(coordinate_arrays,beams)
        for c in (task.runtime_entries_cache1,task.runtime_entries_cache2)
            plan=c[][1].turn_plan
            @test plan.fills[]==1
            @test all(b->isequal(b.cell.value,b.base),plan.bindings)
            @test plan.row.nominal==plan.row.values
        end
        rm(file)
        execute!(task,beams...)
        @test task.next_turn[] == 1 && only(values(task.turn_streams.committed)).next==1
        @test only(turn_value_provenance(a)).fields[1,[2,4]]==[1.e-7,1.e-7]
    end
end
