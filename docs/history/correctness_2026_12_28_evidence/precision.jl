# Inject one declared example parameter per call, independent of the guard.
using Octopus
wide(v::AbstractFloat) = BigFloat(v)
wide(v::Union{Tuple,AbstractArray}) = map(wide,v)
wide(v) = v
for (kind,meta) in sort!(collect(Octopus.ELEMENT_META_BY_KIND);by=first)
    kind === :line && continue
    build=meta.friendly_constructor
    p=delete!(copy(Octopus.params(meta.example)), :numeric_type)
    for (key,v) in sort!(collect(p);by=first)
        w=wide(v)
        typeof(w) === typeof(v) && continue
        q=merge(p,Dict(key=>w))
        result=try
            spec=build(;numeric_type=Float32,q...)
            value=Octopus.params(spec)[key]
            typeof(value) === typeof(w) ? "kept" : "narrowed"
        catch err
            msg=sprint(showerror,err)
            err isa ArgumentError && occursin("BigFloat",msg) || rethrow()
            occursin("`$key`",msg) ? "refused" : "wrong name"
        end
        println(kind, '\t', key, '\t',result)
    end
end
