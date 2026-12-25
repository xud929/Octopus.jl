using Octopus,Test
function pair(device)
    n=64
    policy = device ? CUDAExecutionPolicy(turn_value_buffer=:auto) : CPUThreadsExecutionPolicy(threads=4)
    energies = [1e12+2.9e4*i for i in 0:n]
    e = @knob rampslowpair.E = TurnProgram(energies)
    ref = ReferenceParticle(:proton; E0=e)
    t = StrongStrongTask((DriftSpec{Float32}(L=0),),
                         (ThinAcceleratingCavitySpec{Float32}(4e8;voltage=2.9e4),);
                         reference_programs=(ref,ref),policy,loss_report=false)
    beams = ntuple(i -> Beam(i+4,policy,Float32;reference=ref,npart=1e9,emit=(1e-8,1e-8,1e-7),rng_id=66244+i),2)
    for (i,b) in enumerate(beams)
       foreach(v -> fill!(v,0f0),coordinate_arrays(b))
       fill!(b.rep.px,i==1 ? 1f-3 : 1.9f-3)
    end
    control=map(b->Array(b.rep.px),beams)
    p=beams[1].reference.p0c
    execute!(t,beams...;turns=13)
    execute!(t,beams...;turns=n-13)
    for (i,b) in enumerate(beams)
        x=Array(b.rep.px)
        expected = control[i].*(p/b.reference.p0c)
        @test all(abs.(x .- expected) .<= eps.(Float32.(expected)))
        println((;device,beam=i,slots=length(t.turn_streams.ramps[i].data),error=maximum(abs.(x .- expected))))
    end
end
pair(false)
pair(true)
