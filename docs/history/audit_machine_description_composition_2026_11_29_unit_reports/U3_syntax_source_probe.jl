using Octopus, Test

@testset "U3 malformed included TOML names its source" begin
    mktempdir() do dir
        entry, broken = joinpath(dir, "entry.toml"), joinpath(dir, "broken_fragment.toml")
        write(entry, "format = 2\ninclude = [\"broken_fragment.toml\"]\n")
        write(broken, "[unterminated\n")
        message = try
            read_machine(entry)
            "ACCEPTED"
        catch err
            sprint(showerror, err)
        end
        println("U3-4_ERROR ", message)
        @test occursin("not valid TOML", message)
        @test occursin(basename(broken), message)
    end
end
