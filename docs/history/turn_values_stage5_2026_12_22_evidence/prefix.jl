using Octopus, Test
p=CPUThreadsExecutionPolicy(threads=4)
function close_program(key)
    values = [2.50e9,2.60e9,2.70e9]
    numeric = [ReferenceParticle(:proton; E0=v) for v in values]
    path = gensym(:energy)
    e = Octopus._knob_define!(path, TurnProgram(getproperty.(numeric,key)))
    r = ReferenceParticle(:proton;key=>e)
    a = ThinAcceleratingCavitySpec(1e9; voltage=1e8,reference=r)
    rec = Phase6DRep(ntuple(i->[i == 2 ? .001 : 0.],6)...)
    task = TrackingTask((a,);reference_program=r,policy=p)
    execute!(task,rec;turns=2)
    @test rec[1][2] ≈ .001*numeric[1].p0c/numeric[3].p0c rtol=8eps()
    @test task.next_turn[] == 2
    return rec[1]
end
@testset "program keys" begin
    for k in Octopus._REFERENCE_ENERGY_KEYS
        println(k," ",close_program(k))
    end
end
