using Octopus, Test

@testset "Machine description neighbour controls" begin
    @testset "Literal labels and generated suffixes coexist" begin
        objects = (DriftSpec(; name="QF", L=1.0), DriftSpec(; name="QF", L=2.0),
                   DriftSpec(; name="QF#2", L=3.0))
        machine = Machine(Lattice("RING"; line=BeamLine("RING", objects...)))
        @test parse_machine(machine_toml(machine)) == machine
    end
    @testset "Mixed saved-data versions assemble with source receipts" begin
        a = Lattice("A"; line=BeamLine("A", DriftSpec(; L=1.0)))
        b = Lattice("B"; line=BeamLine("B", DriftSpec(; L=2.0)))
        mktempdir() do dir
            one, two = joinpath(dir, "one.toml"), joinpath(dir, "two.toml")
            write_machine(one, a)
            write_machine(two, Machine(b; data=(note="saved",)); split=:section)
            machine, receipt = read_machine(one, two; name="M", receipt=true)
            @test machine.data[:note] == "saved"
            @test receipt.format == 2
            @test source_location(receipt, "lattices.A.elements.DRIFT").file == realpath(one)
            @test endswith(source_location(receipt, "lattices.B.elements.DRIFT").file, "elements.toml")
        end
    end
end
