using Octopus, Test
for file in ("U1_probes.jl", "U2_equality_followup_probe.jl", "U2_primitive_registration_probe.jl", "U2_container_shape_probe.jl", "U3_typed_fold_probe.jl")
    println("AUDIT FOLLOWUP ", file)
    flush(stdout)
    try
        include(joinpath(@__DIR__, file))
    catch err
        println("PROBE ERROR ", file, ": ", sprint(showerror, err, catch_backtrace()))
    end
    flush(stdout)
end
