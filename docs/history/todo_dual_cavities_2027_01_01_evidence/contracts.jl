using Octopus, ForwardDiff
@assert realpath(pathof(Octopus)) == realpath("src/Octopus.jl")
@assert Threads.nthreads() == 4 && Octopus.CUDA.functional()
@assert Base.get_extension(Octopus, :OctopusForwardDiffExt) !== nothing
println("Julia ",VERSION,", threads ",Threads.nthreads(),", ForwardDiff ",pkgversion(ForwardDiff),
        ", GPU ", Octopus.CUDA.name(Octopus.CUDA.device()))
for k in (:line, :thin_rf_cavity, :thin_accelerating_cavity)
    ctor = element_meta(k).friendly_constructor
    for query in (k,ctor)
        help = sprint(io -> element_help(io,query))
        @assert occursin("Element kind: :$k",help) && occursin("Construction:",help)
    end
    println("element_help ", k, " ",ctor)
end
let v = validate_element_metadata()
    @assert v.passed
    println("element metadata passed, errors ",length(v.errors))
end
mktempdir() do root
    path = write_registry_snapshot(joinpath(root, "registry_snapshot.md"))
    @assert read(path) == read("docs/registry_snapshot.md")
    println("registry snapshot matches")
end
let v = validate(SymplecticityContract())
    @assert v.status === :passed
    println("SymplecticityContract ",v.status,", ThinRFCavity residual ",v.metrics[:ThinRFCavity_residual])
end
flush(stdout)
