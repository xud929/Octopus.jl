using Octopus, Test

@testset "Machine composition: saved BigFloat values survive ambient arithmetic contexts" begin
    lattice = Lattice("R"; line=BeamLine("R", DriftSpec(; L=1.0)))
    point, values = setprecision(BigFloat, 256) do
        delta = ldexp(one(BigFloat), -200)
        point = LinearOptics{BigFloat}(; beta=(1, 2, 3), R=(1, 0, 0, -one(BigFloat) + delta))
        point, [BigFloat(pi), exp(one(BigFloat)), BigFloat("1.1"), one(BigFloat) / 3]
    end
    @testset "Coupled record validation uses saved precision" begin
        text = machine_toml(Machine(lattice; data=(point=point,)))
        loaded = setprecision(BigFloat, 128) do
            result = parse_machine(text)
            @test precision(BigFloat) == 128
            result
        end
        @test isequal(loaded.data[:point].twiss.R, point.twiss.R)
    end
    @testset "Saved scalar parsing uses nearest rounding" begin
        text = machine_toml(Machine(lattice; data=(values=values,)))
        loaded = setrounding(BigFloat, RoundDown) do
            result = parse_machine(text)
            @test rounding(BigFloat) == RoundDown
            result
        end
        @test isequal(loaded.data[:values], values)
    end
end
