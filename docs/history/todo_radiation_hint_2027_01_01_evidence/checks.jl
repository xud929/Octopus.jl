using Octopus, Test
println("Julia ", VERSION, " / ", Threads.nthreads(), " threads")
@testset "Radiation advice and tracking control" begin
    # Deliberately separate the diagnostic range from map formation.
    turns = (4., 8., 16.)
    beta = (1e160, 1e-200, 3.)
    spec = LumpedRadSpec(; damping_turns=turns, beta, emit=beta, rng_id=4241)
    @test params(spec)[:emit] == beta
    @test_throws "non-finite excitation" compile_runtime(spec)
    ordinary = LumpedRadSpec(; damping_turns=turns, beta=(0.25, 2., 3.), emit=(4e-6, 2e-6, 3e-6), rng_id=4242)
    rep = Phase6DRep(ntuple(i -> zeros(4), 6)...)
    execute!(TrackingTask((ordinary,); policy=CPUThreadsExecutionPolicy()), rep)
    @test all(x -> all(isfinite, x) && any(!iszero, x), coordinate_arrays(rep))
    for (query, T) in ((LumpedRadSpec, LumpedRadSpec), (:lumped_radiation, ElementSpec{:lumped_radiation}))
        help = sprint(element_help, query)
        @test occursin("Spec type: $T", help)
        @test occursin("Element kind: :lumped_radiation", help) && occursin("emit", help)
    end
    # The accompanying Architecture integrity block validates the full
    # element registry and compares the generated snapshot byte for byte.
end
