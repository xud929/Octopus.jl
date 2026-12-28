# Execute the published snippet on a new file and check the two entrances.
using Octopus
page = read(joinpath(pkgdir(Octopus), "docs", "public_api.md"), String)
section = split(page, "### Replace a beam between turns")[2]
code = split(split(section, "```julia")[2], "```")[1]
mktempdir() do dir
    cd(dir) do
        beams = Base.include_string(Main, String(code) * "\n(a, b)", "public_api.md")
        out = TaskOutput("windows.h5")
        values = read(out, :beam_references).current_value
        starts = read(out, :execution).start_turn
        @assert values == [100e9, 110e9] && starts == [0, 2]
        for beam in beams
            @assert all(v -> all(isfinite, v), coordinate_arrays(beam))
        end
        println("window starts ", starts, " reference energies ", values)
    end
end
