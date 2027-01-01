using Octopus
@assert realpath(pathof(Octopus)) == realpath("src/Octopus.jl")
println("Julia ",VERSION,", threads ",Threads.nthreads())
@assert Threads.nthreads() == 4
@assert Octopus.CUDA.functional()
println(Octopus.CUDA.name(Octopus.CUDA.device()))
let v = validate_element_metadata()
    @assert v.passed
    println("element metadata passed, errors ",length(v.errors))
end
for k in sort!(collect(keys(Octopus._FOLDED_NAMED_STRENGTHS)))
    ctor = element_meta(k).friendly_constructor
    for query in (k,ctor)
        help = sprint(io -> element_help(io,query))
        @assert occursin("Element kind: :$k",help) && occursin("Construction:",help)
    end
    println("element_help ", k, " ",ctor)
end
@assert registry_snapshot_markdown() == read("docs/registry_snapshot.md",String)
println("registry snapshot matches")
flush(stdout)
