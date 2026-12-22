using Octopus
using Test
import CUDA
@assert CUDA.functional()
e=@knob tv5empty.e=TurnProgram([2.5e9,2.6e9,2.7e9])
r=ReferenceParticle(:proton;E0=e)
@testset "empty beam after a nonempty run" begin
    for device in (false,true)
        b(n) = Phase6DRep(ntuple(i->device ? CUDA.zeros(Float64,n) : zeros(n),6)...)
        g=GaussianStrongBeamSpec(kbb=1e-9,klum=1.,beta=(1.,1.),sigma=(1e-3,1e-3),ns=1)
        a=RunArtifact(storage=:memory,append=true)
        policy=device ? CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=32)) : CPUThreadsExecutionPolicy()
        t=TrackingTask((ThinAcceleratingCavitySpec(1e9;voltage=1e8),g);reference_program=r,artifact=a,policy,loss_report=false)
        execute!(t,b(1))
        execute!(t,b(0))
        w = read(TaskOutput(a),:luminosity;name="strong_beam_1")
        @show device w.turn w.value
        @test w.turn == [0]
        close(a.image)
    end
end
