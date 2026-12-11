# U0 exploration (tree 65d772b): the instance list's element types, parameter value types, class turns.
ENV["OCTOPUS_TRIAGE_ONLY"] = "__u0_no_instance__"
const WT = "/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a08c932848163dc91"
redirect_stdout(devnull) do
    include(joinpath(WT, "validation", "rounding_triage.jl"))
end
insts = all_instances()
println("instances: ", length(insts))
ptypes = Dict{Any,Int}()
function walkp(el, acc)
    if el isa Tuple
        foreach(e -> walkp(e, acc), el)
    elseif el isa ElementSpec
        for (k, v) in getfield(el, :params)
            acc[(O.kind(el), k, typeof(v))] = get(acc, (O.kind(el), k, typeof(v)), 0) + 1
            v isa ElementSpec && walkp(v, acc)
            v isa Tuple && any(x -> x isa ElementSpec, v) && foreach(x -> x isa ElementSpec && walkp(x, acc), v)
        end
    else
        acc[("op", typeof(el).name.name, nothing)] = get(acc, ("op", typeof(el).name.name, nothing), 0) + 1
    end
end
for T in (Float64, Float32)
    tys = Dict{Any,Int}()
    turns = Dict{Int,Int}()
    for inst in insts
        el = inst.build(T)
        tys[typeof(el) isa DataType && el isa ElementSpec ? ("spec", O.kind(el)) : (el isa Tuple ? ("tuple", length(el)) : ("other", nameof(typeof(el))))] = 1
        T === Float64 && walkp(el, ptypes)
        ct = O._tracked_rounding_class(el).turns
        turns[ct] = get(turns, ct, 0) + 1
        ct != 3 && println("TURNS | ", inst.label, " | ", T, " | ", ct)
    end
    println(T, " turns histogram ", turns)
    println(T, " element shapes: ", join(sort!(string.(collect(keys(tys)))), "; "))
end
println("== parameter value types (kind, key, type) not Float64/Int/Bool/Symbol")
for (k, n) in sort!(collect(ptypes); by=string)
    k[3] in (Float64, Int64, Bool, Symbol, Nothing) && continue
    println("  ", k, " x", n)
end
