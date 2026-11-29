using Octopus, Test

@testset "U3 ordinary top-level saved sha256 is not a bulk reference" begin
    digest = repeat("a", 64)
    model = Machine(Lattice("RING"; line=BeamLine("RING", DriftSpec(; L=1.0)));
                    data=(sha256=digest, note="ordinary provenance"))
    text = machine_toml(model)
    @test parse_machine(text).data[:sha256] == digest
    references = Octopus._toml_referenced_digests(Octopus.TOML.parse(text))
    println("U3-3_REFERENCED_DIGESTS ", references)
    @test isempty(references)
    mktempdir() do dir
        for split in (:none, :lattice, :section)
            path = joinpath(dir, string(split) * ".toml")
            @test_nowarn write_machine(path, model; split=split)
            @test read_machine(path).data[:sha256] == digest
        end
    end
end
