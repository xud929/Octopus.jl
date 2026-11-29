using Octopus, Test
for file in ("U1_probes.jl", "U2_probe.jl", "U3_probes.jl", "U3_sha_key_probe.jl", "U3_syntax_source_probe.jl")
    println("AUDIT PROBE ", file)
    flush(stdout)
    try
        include(joinpath(@__DIR__, file))
    catch err
        println("PROBE ERROR ", file, ": ", sprint(showerror, err, catch_backtrace()))
    end
    flush(stdout)
end
