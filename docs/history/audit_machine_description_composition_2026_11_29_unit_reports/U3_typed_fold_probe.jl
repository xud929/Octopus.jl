using Octopus, TOML, Test

@testset "U3 typed bend aliases use reader numeric context" begin
    # Keep L identical in both documents, to isolate rounding of the alias
    # before angle/L. The writer prints Float32 values as their exact Float64.
    length_as_written = Float64(Float32(0.1))
    text = """
    format = 1
    [machine]
    name = "R"
    knob_roots = []
    lattices = ["R"]
    [lattices.R]
    eltype = "Float32"
    knob_roots = []
    line = "R"
    [lattices.R.elements.B]
    kind = "sbend"
    name = "B"
    numeric_type = "Float32"
    L = $(length_as_written)
    angle = 0.01
    [lattices.R.lines.R]
    members = [{ref = "B", path = "R/B"}]
    """
    mktempdir() do dir
        authoring, canonical = joinpath(dir, "authoring.toml"), joinpath(dir, "canonical.toml")
        write(authoring, text)
        model = read_machine(authoring)
        write_machine(canonical, model)
        @test read_machine(canonical) == model
        println("U3-5_READER_H ", getparam(only(line_entries(model[:R])).spec, :h))
        changes = machine_diff(authoring, canonical)
        println("U3-5_DIFF_COUNT ", length(changes))
        foreach(println, changes)
        @test isempty(changes)
    end
end
