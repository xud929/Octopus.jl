using Octopus
const O=Octopus
@assert validate_element_metadata().passed
@assert validate_configuration_metadata()
println("element and configuration metadata passed")
n=Ref(0)
for (k,m) in sort!(collect(O.ELEMENT_META_BY_KIND);by=first)
    for query in (k, m.stored_kernel_of === nothing ? m.friendly_constructor : m.spec_type)
        io=IOBuffer()
        element_help(query; io)
        @assert occursin("Element kind: :$k\n",String(take!(io))) k
        n[]+=1
    end
end
println(n[]," element help calls across ",length(O.ELEMENT_META_BY_KIND)," kinds")
solver_help(; io=devnull)
mktempdir() do dir
    path = joinpath(dir,"registry.md")
    write_registry_snapshot(path)
    @assert read(path) == read("docs/registry_snapshot.md")
    println("registry snapshot unchanged")
end
