using Octopus
for c in (PublicConfigurationEffectivenessContract(),ElementParameterEffectivenessContract())
    println("starting ",typeof(c)," CPU-only")
    flush(stdout)
    r=validate(c)
    println(typeof(c)," ",r.status," ",r.message)
    for k in (:beam_initialization_cpu,:beam_initialization_cuda,:machine_description)
        haskey(r.metrics,k) && println(k," ",r.metrics[k])
    end
    flush(stdout)
    @assert r.status === :passed
end
