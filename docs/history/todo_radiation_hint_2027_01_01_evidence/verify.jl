# Run from the project root in a fresh Julia process.
using Octopus, Test
@assert realpath(pathof(Octopus)) == realpath("src/Octopus.jl")

function refusal(f)
    e = try
        f()
        nothing
    catch err
        err
    end
    @test e isa ArgumentError
    msg = sprint(showerror, e)
    @test occursin("`sigma`", msg) && occursin("removed in the API cleanup", msg)
    return msg
end

@testset "Radiation migration advice" begin
    turns = (4., 8., 16.)
    raw(; kw...) = ElementSpec{:lumped_radiation}(; damping_turns=turns, kw...)
    a = (1e160, 1e-200, 3.)
    edge = (floatmax(), nextfloat(0.), floatmin())
    ordinary = (1e-3, 2e-3, 3e-3)
    optics = (0.25, 2., 3.)
    for (s, b) in ((a,a), (a,prevfloat.(a)), (a,nextfloat.(a)), (edge,edge),
                   ((1e160,1e-200,0.),(1e100,1e-300,2.)), (ordinary,optics))
        expected = setprecision(BigFloat, 512) do
            Float64.(BigFloat.(s).^2 ./ BigFloat.(b))
        end
        @test all(isfinite, expected) && all(iszero.(expected) .== iszero.(s))
        @test (s.^2 ./ b != expected) == (s != ordinary)
        for form in (identity, collect)
            msg = refusal(() -> raw(; sigma=form(s), beta=form(b)))
            m = match(r"here: emit = \(([^)]+)\)$", msg)
            @test m !== nothing
            got = Tuple(parse.(Float64, split(m[1], ',')))
            println((form, got, expected))
            @test got == expected
            if got == expected
                spec = LumpedRadSpec(; damping_turns=turns, beta=b, emit=got)
                @test params(spec)[:emit] == expected
                # Compilation forms beta * emit in the element precision.
                # Only the ordinary example is a tracking-range control.
                s == ordinary && @test compile_runtime(spec).is_excitation
            end
        end
    end
    for flag in (false, true)
        msg = refusal(() -> raw(; sigma=(-1,-2,-3), beta=a, is_excitation=flag))
        @test occursin("here: drop `sigma`", msg)
        @test occursin("and the `is_excitation = true` beside it", msg) == flag
    end
    @test !compile_runtime(LumpedRadSpec(; damping_turns=turns)).is_excitation
    @test !occursin("here:", refusal(() -> raw(; sigma=a)))
end
println("OCT-RADIATION-SIGMA-HINT verified")
