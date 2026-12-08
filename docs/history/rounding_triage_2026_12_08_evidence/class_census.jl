# Census of the cross-backend rounding classes on this tree (the triage session's step 0/1):
# every registry kind at its measurement point and every regime-table row, in both precisions;
# prints the class's bounds per precision and the T1-on-bounds ratio (Float32 ulps / Float64 ulps,
# both counted in their own type: a pure rounding class has a ratio of order one).
using Octopus
const O = Octopus
rows = Any[]
for T in (Float64, Float32)
    for kind in sort(collect(keys(O.ELEMENT_META_BY_KIND)))
        inst = try
            O._cross_backend_in_precision(O._example_measurement_point(kind), T)
        catch e
            push!(rows, (T, "example: $(kind)", nothing, first(sprint(showerror, e), 120))); continue
        end
        cls = try O._tracked_rounding_class(inst) catch e; first(sprint(showerror, e), 120) end
        push!(rows, (T, "example: $(kind)", cls, ""))
    end
    for r in O._cross_backend_regime_instances(T)
        cls = try O._tracked_rounding_class(r.element) catch e; first(sprint(showerror, e), 120) end
        push!(rows, (T, "regime: " * r.label, cls, ""))
    end
end
println("rows: ", length(rows))
f64 = Dict{String,Any}(); f32 = Dict{String,Any}()
for (T, label, cls, err) in rows
    (T === Float64 ? f64 : f32)[label] = cls === nothing ? err : cls
end
open(ARGS[1], "w") do io
    println(io, join(["label", "measured", "turns", "bitwise", "ulp_coords", "bound64", "bound32", "ratio32_64", "regime", "why"], '\t'))
    for label in sort(collect(union(keys(f64), keys(f32))))
        c = get(f64, label, nothing); c32 = get(f32, label, nothing)
        if !(c isa O.CrossBackendRounding)
            println(io, label, "\tERROR\t\t\t\t\t\t\t\t", c); continue
        end
        b64 = c.ulp_bound
        b32 = c32 isa O.CrossBackendRounding ? O._cross_backend_bound(c32, Float32) : nothing
        ratio = (b32 === nothing || b64 == 0) ? "" : string(round(b32 / b64; sigdigits=3))
        println(io, join(Any[label, c.measured, c.turns, join(O._bitwise_coordinates(c), ","), join(O._ulp_coordinates(c), ","),
            b64, something(b32, ""), ratio, c.regime, replace(c.why, '\t' => ' ', '\n' => ' ')], '\t'))
    end
end
println("written ", ARGS[1])
