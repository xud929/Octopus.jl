using Octopus, Test
@show pathof(Octopus) VERSION Threads.nthreads() Octopus.CUDA.functional()
@assert Octopus.CUDA.functional()
@show Octopus.CUDA.name(Octopus.CUDA.device())
@assert registry_snapshot_markdown() == read("docs/registry_snapshot.md",String)
@assert validate_configuration_metadata()
@assert validate_element_metadata().passed
element_help(;io=devnull)
element_help(:line;io=devnull)
solver_help(;io=devnull)
@assert any(e -> endswith(e.title,"/ring_integration.jl"), example_catalog())
println("metadata, help and catalogue passed")
flush(stdout)
for c in (AnalysisOptionEffectivenessContract(), TwissDispersionIdentityContract(),
          PublicConfigurationEffectivenessContract())
    r=validate(c)
    @show typeof(c) r.status r.message
    flush(stdout)
    @assert r.status === :passed
end
