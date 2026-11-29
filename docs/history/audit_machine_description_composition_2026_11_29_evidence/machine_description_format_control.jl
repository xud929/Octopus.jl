using Octopus, Test
@testset "Snapshot versions require integer tokens" begin
    text = machine_toml(Machine(Lattice("RING"; line=BeamLine("RING", DriftSpec(; L=1.0)))))
    for token in ("true", "1.0", "2.0")
        @test_throws ArgumentError parse_machine(replace(text, "format = 1" => "format = " * token))
    end
end
