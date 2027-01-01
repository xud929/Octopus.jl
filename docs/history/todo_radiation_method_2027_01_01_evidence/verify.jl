# Run in a fresh process with julia --startup-file=no --project=. from the project root.
using Octopus, Test
@assert realpath(pathof(Octopus)) == realpath("src/Octopus.jl")

@testset "Radiation admission and stream ownership" begin
    O = Octopus
    R = ElementSpec{:lumped_radiation}
    args = (; damping_turns=(4.,5.,6.), emit=(1e-6,2e-6,3e-6))
    held(id) = O._rng_id_held_by(id, :lumped_radiation)
    counter() = O._GLOBAL_RNG_ID_COUNTER[]
    function refused(f)
        err = try
            f()
            nothing
        catch e
            e
        end
        @test err isa ArgumentError && occursin("lumped_radiation.tracking_method", err.msg)
    end

    # Put an unrelated holder immediately ahead of the counter. Check the
    # next actual assignment as well as the registry after each rejection.
    function isolated(f)
        reset_rng_id_counter!(70)
        claim_rng_id!(71; consumer=:beam)
        refused(f)
        @test counter() == 70 && O._rng_id_held_by(71, :beam) && !held(71)
        @test !O._rng_id_held(72) && !O._rng_id_held(170)
        @test next_rng_id!() == 72
    end
    for bad in (0, Symplectic6DMap, Symplectic6DMap(), AbstractTrackingMethod)
        for id in (0,170), ctor in (LumpedRadSpec, LumpedRadSpec{Float32}, R)
            isolated(() -> ctor(; args..., tracking_method=bad, rng_id=id))
        end
        isolated(() -> R(Dict{Symbol,Any}(pairs((; args..., tracking_method=bad, rng_id=170)))))
        reset_rng_id_counter!(70)
        base = LumpedRadSpec(; args..., name="R", rng_id=171)
        lattice = Lattice(BeamLine("L", base))
        refused(() -> with_overrides(lattice, "L/R" => (rng_id=170, tracking_method=bad)))
        refused(() -> compile_runtime(base, bad))
        params(base)[:tracking_method] = bad
        refused(() -> compile_runtime(base))
        @test counter() == 70 && held(171) && !O._rng_id_held(170)
    end

    # A nonzero input and nonzero emittance exercise both components.
    ctx = TrackingContext(seed=987, turn=2)
    q = (0.1,0.2,0.3,0.4,0.5,0.6)
    reset_rng_id_counter!(70)
    auto = LumpedRadSpec(; args...)
    @test auto.rng_id == counter() == 71 && held(71)
    @test tracking_method(auto) === Radiation6DMap()
    @test compile_runtime(LumpedRadSpec(; args..., tracking_method=nothing, rng_id=170)).method === Radiation6DMap()
    @test_throws "rng_id" compile_runtime(R(; args...))
    @test_throws "rng_id" compile_runtime(R(; args..., rng_id=0))
    refused(() -> compile_runtime(auto, nothing))
    @test !isempty(supported_tracking_methods(R))
    for M in supported_tracking_methods(R), m in (M, M())
        f = LumpedRadSpec(; args..., rng_id=170, tracking_method=m)
        r = R(; args..., rng_id=170, tracking_method=m)
        w = compile_runtime(f)
        @test tracking_method(r) === w.method === M()
        @test (w.is_damping, w.is_excitation) == (M !== Diffusion6DMap, M !== Damping6DMap)
        @test w.rng_id == 170 && held(170)
        @test w(ctx,1,q...) == compile_runtime(r)(ctx,1,q...) != q
        @test compile_runtime(auto,m).method === M() && compile_runtime(auto,m).rng_id == 71
    end
    @test counter() == 71
end
println("OCT-RADIATION-METHOD verified")
