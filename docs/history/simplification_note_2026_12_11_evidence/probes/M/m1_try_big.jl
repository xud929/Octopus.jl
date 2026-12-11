# M1 step 0: what fails when a strong beam is built in BigFloat (tree 634d7d3), with no methods added.
using Octopus
const O = Octopus
setprecision(BigFloat, 256)
for k in sort!([k for k in keys(O.ELEMENT_META_BY_KIND) if occursin("strong", string(k))])
    println("kind ", k, " stored_kernel_of=", O.ELEMENT_META_BY_KIND[k].stored_kernel_of)
end
rows = O._cross_backend_regime_instances(Float64)
sb = [r for r in rows if occursin("strong", r.label)]
println("regime rows holding a strong beam: ", length(sb))
for r in sb
    println("  ", r.label, " :: ", typeof(r.element).name.name)
end
el = rows[findfirst(r -> r.label == "strong beam elliptic", rows)].element
try
    b = O._cross_backend_in_precision(el, BigFloat)
    println("built: ", typeof(b))
    t = TrackingTask((b,))
    println("task built")
catch err
    println("ERROR: ", sprint(showerror, err)[1:min(end, 600)])
    for (i, fr) in enumerate(stacktrace(catch_backtrace()))
        i > 25 && break
        println("   ", fr)
    end
end
