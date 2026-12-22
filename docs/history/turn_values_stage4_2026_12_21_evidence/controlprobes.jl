using Test,Octopus
import CUDA
@testset "Frame controls" begin
    @testset "Mask-specific preflight" begin
        rep = Phase6DRep(ntuple(_ -> CUDA.zeros(Float64,1),6)...)
        w = compile_runtime(GaussianStrongBeamSpec(;kbb=1e-9,beta=(1.,1.),sigma=(1e-3,1e-3),
                                                   ns=1,x_offset=1e-5*TURN))
        ctx = TrackingContext()
        p = Octopus._resolve_execution_policy(CUDAExecutionPolicy(launch=CUDALaunchConfig(threads=32)),rep)
        before = length(Octopus._CUDA_PREFLIGHT_CHECKED)
        for active in (false,true)
            allow_lost_particles(;enabled=active) do
                Octopus._cuda_preflight!(rep,(w,),1,p,ctx)
                kernel, _, _, _, mask = Octopus._cuda_wrapped_strong_beam_kernel(rep,w,ctx)
                @show typeof(mask) CUDA.maxthreads(kernel) length(Octopus._CUDA_PREFLIGHT_CHECKED)-before
            end
        end
        @test length(Octopus._CUDA_PREFLIGHT_CHECKED)-before == 2
    end
    @testset "Replay protects the old luminosity rows" begin
        a = RunArtifact(;storage=:memory,append=true,record_turn_values=true)
        g = GaussianStrongBeamSpec{Float32}(;kbb=1e-9,beta=(1.,1.),sigma=(1e-3,1e-3),ns=1)
        p = CPUThreadsExecutionPolicy(threads=1)
        build(x) = TrackingTask((DriftSpec{Float32}(L=1.,x_offset=x),g);policy=p,artifact=a,loss_report=false)
        fresh() = Phase6DRep(ntuple(i -> Float32[i*1e-5],6)...)
        rows() = read(TaskOutput(a),:luminosity;name="strong_beam_1").turn
        execute!(build(0.),fresh();turns=2)
        @test rows() == [0,1]
        b = fresh()
        @test_throws "x_offset" execute!(build(TurnValue([1e100];name="offset")),b;start_turn=0,turns=1)
        @test coordinate_arrays(b) == coordinate_arrays(fresh())
        @test rows() == [0,1]
        close(a.image)
    end
    include("key.jl")
end
