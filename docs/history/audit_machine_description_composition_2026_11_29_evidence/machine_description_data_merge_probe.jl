using Octopus, Test
@testset "Machine composition: complete-file data definitions compare their saved representation" begin
    a = Lattice("A"; line=BeamLine("A", DriftSpec(; name="D", L=1.0)))
    b = Lattice("B"; line=BeamLine("B", DriftSpec(; name="D", L=2.0)))
    point = setprecision(BigFloat, 256) do
        LinearOptics{BigFloat}(; beta=(BigFloat("1.2345678901234567890123456789"), 2, 3))
    end
    @testset "Identical saved records merge" begin
        mktempdir() do dir
            first_file, second_file = joinpath(dir, "first.toml"), joinpath(dir, "second.toml")
            write_machine(first_file, Machine(a; data=(ip=point,)))
            write_machine(second_file, Machine(b; data=(ip=point,)))
            restored = read_machine(first_file, second_file; name="AB")
            @test restored == Machine("AB"; lattices=(a, b), data=(ip=point,))
            @test precision(restored.data[:ip].twiss.beta[1]) == 256
        end
    end
    @testset "Different saved scalar types conflict" begin
        mktempdir() do dir
            first_file, second_file = joinpath(dir, "first.toml"), joinpath(dir, "second.toml")
            write_machine(first_file, Machine(a; data=(value=1.0f0,)))
            write_machine(second_file, Machine(b; data=(value=1.0,)))
            error = try
                read_machine(first_file, second_file; name="AB")
                nothing
            catch err
                err
            end
            @test error isa ArgumentError
            message = error === nothing ? "ACCEPTED" : sprint(showerror, error)
            @test occursin(first_file, message) && occursin(second_file, message)
        end
    end
end
