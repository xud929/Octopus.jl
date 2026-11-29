using Octopus, TOML, Test

function u3_write_doc(path, document)
    open(path, "w") do io
        TOML.print(io, document; sorted=true)
    end
end

@testset "U3 file composition leads" begin
    @testset "accepted strength aliases do not become model differences" begin
        q = QuadrupoleSpec(; name="QF", L=0.2, k1=1.0)
        model = Machine(Lattice("RING"; line=BeamLine("RING", q)))
        mktempdir() do dir
            canonical, authoring = joinpath(dir, "canonical.toml"), joinpath(dir, "authoring.toml")
            write_machine(canonical, model)
            document = TOML.parsefile(canonical)
            definition = document["lattices"]["RING"]["elements"]["QF"]
            kn = pop!(definition, "kn")
            @assert kn[2] == 1.0
            definition["k1"] = 1.0
            u3_write_doc(authoring, document)
            a, b = read_machine(canonical), read_machine(authoring)
            println("U3-1_EQUAL_READ_MODELS ", a == b)
            @test a == b
            changes = machine_diff(canonical, authoring)
            println("U3-1_DIFF_COUNT ", length(changes))
            foreach(println, changes)
            @test isempty(changes)
            @test isempty(machine_diff(authoring, b))
        end
    end
    @testset "dotted definition errors name their actual source fragment" begin
        a = DriftSpec(; name="A.OK", L=1.0)
        b = DriftSpec(; name="Z.BAD", L=2.0)
        document = TOML.parse(machine_toml(Machine(Lattice("RING"; line=BeamLine("RING", a, b)))))
        definitions = pop!(document["lattices"]["RING"], "elements")
        definitions["Z.BAD"]["L"] = "bad length"
        document["format"] = 2
        document["include"] = ["a.toml", "b.toml"]
        mktempdir() do dir
            entry, file_a, file_b = joinpath(dir, "entry.toml"), joinpath(dir, "a.toml"), joinpath(dir, "b.toml")
            u3_write_doc(entry, document)
            u3_write_doc(file_a, Dict("lattices"=>Dict("RING"=>Dict("elements"=>Dict("A.OK"=>definitions["A.OK"])))))
            u3_write_doc(file_b, Dict("lattices"=>Dict("RING"=>Dict("elements"=>Dict("Z.BAD"=>definitions["Z.BAD"])))))
            message = try
                read_machine(entry)
                "ACCEPTED"
            catch err
                sprint(showerror, err)
            end
            println("U3-2_ERROR ", message)
            @test occursin("bad length", message)
            source = match(r"Source: ([^\n]+)", message)
            @test source !== nothing
            if source !== nothing
                @test startswith(source.captures[1], realpath(file_b))
            end
        end
    end
end
