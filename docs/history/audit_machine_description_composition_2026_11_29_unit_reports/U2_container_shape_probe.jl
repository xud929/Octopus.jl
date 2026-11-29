using Octopus, Test, TOML
@testset "U2 saved container payloads require TOML arrays" begin
    model = Machine(Lattice("RING"; line=BeamLine("RING", DriftSpec(; L=1.0)));
                    data=(tuple=(), dictionary=Dict{String,Any}(), array=[7]))
    doc = TOML.parse(machine_toml(model))
    for (name, field) in (("tuple", "values"), ("dictionary", "entries"), ("array", "size"))
        malformed = deepcopy(doc)
        malformed["data"][name][field] = ""
        text = sprint(io -> TOML.print(io, malformed; sorted=true))
        @test_throws ArgumentError parse_machine(text)
    end
end
