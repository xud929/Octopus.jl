using Octopus, Test
@testset "Stage 3 feature probes" begin
    for ctor in (CPUThreadsExecutionPolicy,MultiProcessExecutionPolicy,CUDAExecutionPolicy)
        @test haskey(policy_option_schema(ctor),:turn_value_buffer)
    end
    @test applicable(TurnValue,(n for n in 1:9))
    @test isdefined(Octopus,:OrnsteinUhlenbeck)
    @test isdefined(Octopus,:RandomWalk)
end
