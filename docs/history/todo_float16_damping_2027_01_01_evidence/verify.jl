# Run with julia --startup-file=no --project=. from the project root.
# Require the exact validation outcomes and Float16 rounding of three
# uncoupled damping factors. This test needs no device or stochastic draws.
using Octopus, Test
@assert realpath(pathof(Octopus)) == realpath("src/Octopus.jl")

@testset "68.3 damping in Float16" begin
    T = Float16
    turns = T.((4, 8, 16))
    b, a, z = T.((1, 1, 1)), T.((0, 0, 0)), T.((0, 0, 0, 0))
    off = T.((-1, -1, -1))
    check(s) = Octopus._validate_lumped_rad_parameters(turns, b, a, s, z, z, z)
    @test all(x -> x < zero(T), off)
    @test !any(x -> x >= zero(T), off)
    @test check(off) === false
    @test check(a) === true
    @test_throws "sigma must be nonnegative" check(T.((-1, 1, -1)))
    for i in 1:3
        @test_throws "sigma must be nonnegative" check(Base.setindex(off, zero(T), i))
        @test_throws "sigma must be nonnegative" check(Base.setindex(a, -one(T), i))
        @test_throws "sigma[$i] must be finite" check(Base.setindex(off, T(NaN), i))
    end

    build(; opts...) = LumpedRadSpec{T}(; damping_turns=turns, opts...)
    @test_throws "omit emit for damping only" build(sigma=off)
    @test_throws "emit[1]" build(emit=off)
    @test_throws "is_excitation = true" build(is_excitation=true)
    @test_throws "beta[2]" compile_runtime(build(beta=(1, 0, 1)))
    @test_throws "eta[4]" compile_runtime(build(eta=(0, 0, 0, NaN)))

    # Each denominator is a power of two. The input coordinates are
    # signed powers of two as well, so scaling introduces no second rounding.
    q = T.((1, -1, 0.5, -0.5, 0.25, -0.25))
    factors = map(t -> T(exp(-1.0 / Float64(t))), turns)
    expected = ntuple(i -> q[i] * factors[cld(i, 2)], 6)
    for spec in (build(), build(tracking_method=Damping6DMap()),
                 build(emit=b, is_excitation=false))
        op = compile_runtime(spec)
        @test Octopus.numeric_type(spec) === T
        @test op.is_damping && !op.is_excitation
        @test op.damping === factors
        @test op(q...) === expected
    end
    @test compile_runtime(build(emit=a)).is_excitation
    @test compile_runtime(build(emit=b)).is_excitation
    println("Float16 factors ", Float64.(factors), ", tracked ", Float64.(expected))
end
println("68.3 verified")
