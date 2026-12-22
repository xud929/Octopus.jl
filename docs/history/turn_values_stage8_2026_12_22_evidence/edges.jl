using Octopus, Test
@testset "Frequency and measured spread" begin
    @test Octopus._spectral_bin_frequency(2,8,1e308) == 2.5e307
    t = TrackingTask((DriftSpec(L=1.),))
    r = Phase6DRep((zeros(2) for _ in 1:6)...)
    m = measure_execution(t,r;variants=[CPUThreadsExecutionPolicy(threads=1)],turns=1,repeats=2)
    @test occursin("larger",m.match_rule)
end
