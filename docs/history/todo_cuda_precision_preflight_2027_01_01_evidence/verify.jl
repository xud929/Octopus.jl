# Standalone, no GPU required. Intercept the first planning call on a
# private representation so the wrong route fails even without a driver.
using Octopus, Test
const O = Octopus
@assert realpath(pathof(O)) == realpath("src/Octopus.jl")
struct PrecisionProbe{T} end
Base.length(::PrecisionProbe) = 1
O.coordinate_arrays(::PrecisionProbe{T}) where {T} = ntuple(_ -> zeros(T,1), 6)
struct ReachedPlanner <: Exception end
O._cuda_segment_plan(::O.ResolvedCUDAExecutionPolicy, ::PrecisionProbe, elems, ctx) =
    throw(ReachedPlanner())

function outcome(f)
    try
        f()
        nothing
    catch e
        e
    end
end

@testset "68.4 host check before CUDA planning" begin
    policy = O.ResolvedCUDAExecutionPolicy(0, 256, :auto)
    spec = ThinRFCavitySpec{Float64}(197e6; strength=1e-4, phase=WhiteNoise(0.01; rng_id=6804), gamma0=100.)
    cavity = compile_runtime(spec)
    @test cavity isa TurnModulated && cavity.inner === cavity.base
    @test O._first_undrawable(cavity, Float16) === nothing
    drift = compile_runtime(DriftSpec{Float16}(L=0.5))
    radiation = compile_runtime(LumpedRadSpec(damping_turns=(4000.,4000.,2000.),
        beta=(0.8,0.072,90.), alpha=(0.,0.,0.), emit=(1e-8,1e-9,1e-6)))
    @test O._first_undrawable(radiation, Float16) === (radiation, Float16)
    expected = outcome(() -> O._check_beam_eltype((cavity,), Float16))
    @test expected isa ArgumentError && all(occursin(s, expected.msg) for s in
        ("ThinRFCavity", "Float16", "Float64", "Remedy"))
    for args in ((), (TrackingContext(),))
        runline(T, op) = outcome(() -> track!(PrecisionProbe{T}(), op, 1, policy, args...))
        @test runline(Float64, cavity) isa ReachedPlanner
        for op in (cavity, (drift,(cavity,)), O.CompositeLine((drift,cavity)),
                   (ntuple(_ -> drift, O._HOST_FUSION_LIMIT + 2)..., cavity))
            err = runline(Float16, op)
            @test err isa ArgumentError && err.msg == expected.msg
        end
        err = runline(Float16, radiation)
        @test err isa ArgumentError && occursin("counter RNG", err.msg) && occursin("LumpedRad", err.msg)
        for k in (:thin_strong_beam, :gaussian_strong_beam)
            beam = compile_runtime(example_spec(ElementSpec{k}))
            beam.last_luminosity = 7
            rep = Phase6DRep(ntuple(_ -> Float32[],6)...)
            err = outcome(() -> track!(rep, beam, 1, policy, args...))
            @test err isa ArgumentError && occursin(string(nameof(typeof(beam))), err.msg)
            @test beam.last_luminosity == 7
        end
    end
end
println("68.4 verified")
